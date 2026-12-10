package com.jolaju.backend.report;

import java.math.BigDecimal;
import java.text.NumberFormat;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.UUID;
import java.util.function.Function;
import java.util.stream.Collectors;

import com.jolaju.backend.bottle.BottleService;
import com.jolaju.backend.bottle.dto.BottleBalanceResponse;
import com.jolaju.backend.client.Client;
import com.jolaju.backend.client.ClientRepository;
import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.delivery.Delivery;
import com.jolaju.backend.delivery.DeliveryRepository;
import com.jolaju.backend.finance.FinanceCategory;
import com.jolaju.backend.finance.FinanceCategoryRepository;
import com.jolaju.backend.finance.FinanceMovement;
import com.jolaju.backend.finance.FinanceMovementRepository;
import com.jolaju.backend.finance.MovementType;
import com.jolaju.backend.finance.Payable;
import com.jolaju.backend.finance.PayableOccurrence;
import com.jolaju.backend.finance.PayableOccurrenceRepository;
import com.jolaju.backend.finance.PayableRepository;
import com.jolaju.backend.order.Order;
import com.jolaju.backend.order.OrderRepository;
import com.jolaju.backend.user.User;
import com.jolaju.backend.user.UserRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Relatórios da gestão (contratos da API §12). Os filtros de data são dias
 * inteiros em hora de Luanda; os valores vêm sempre do PostgreSQL.
 */
@Service
public class ReportService {

	public enum Kind { DELIVERIES, FINANCIAL, PAYABLES, CLIENTS, BOTTLES }

	private static final ZoneId LUANDA = ZoneId.of("Africa/Luanda");
	private static final DateTimeFormatter DATE = DateTimeFormatter.ofPattern("dd/MM/yyyy").withZone(LUANDA);
	private static final DateTimeFormatter DATE_TIME = DateTimeFormatter.ofPattern("dd/MM/yyyy HH:mm")
			.withZone(LUANDA);

	private final DeliveryRepository deliveryRepository;
	private final OrderRepository orderRepository;
	private final ClientRepository clientRepository;
	private final UserRepository userRepository;
	private final FinanceMovementRepository movementRepository;
	private final FinanceCategoryRepository categoryRepository;
	private final PayableRepository payableRepository;
	private final PayableOccurrenceRepository occurrenceRepository;
	private final BottleService bottleService;

	public ReportService(DeliveryRepository deliveryRepository, OrderRepository orderRepository,
			ClientRepository clientRepository, UserRepository userRepository,
			FinanceMovementRepository movementRepository, FinanceCategoryRepository categoryRepository,
			PayableRepository payableRepository, PayableOccurrenceRepository occurrenceRepository,
			BottleService bottleService) {
		this.deliveryRepository = deliveryRepository;
		this.orderRepository = orderRepository;
		this.clientRepository = clientRepository;
		this.userRepository = userRepository;
		this.movementRepository = movementRepository;
		this.categoryRepository = categoryRepository;
		this.payableRepository = payableRepository;
		this.occurrenceRepository = occurrenceRepository;
		this.bottleService = bottleService;
	}

	public static Kind kind(String value) {
		return switch (value == null ? "" : value.toLowerCase(Locale.ROOT)) {
			case "deliveries", "entregas" -> Kind.DELIVERIES;
			case "financial", "financeiro" -> Kind.FINANCIAL;
			case "payables", "contas" -> Kind.PAYABLES;
			case "clients", "clientes" -> Kind.CLIENTS;
			case "bottles", "garrafoes" -> Kind.BOTTLES;
			default -> throw ApiException.notFound("REPORT_NOT_FOUND", "Relatório desconhecido: " + value);
		};
	}

	@Transactional(readOnly = true)
	public ReportTable build(Kind kind, LocalDate from, LocalDate to, String status) {
		LocalDate start = from == null ? LocalDate.now(LUANDA).withDayOfMonth(1) : from;
		LocalDate end = to == null ? LocalDate.now(LUANDA) : to;
		if (end.isBefore(start)) {
			throw ApiException.badRequest("INVALID_RANGE", "A data final é anterior à inicial.");
		}
		String range = "De " + start.format(DateTimeFormatter.ofPattern("dd/MM/yyyy")) + " a "
				+ end.format(DateTimeFormatter.ofPattern("dd/MM/yyyy"));
		Instant fromInstant = start.atStartOfDay(LUANDA).toInstant();
		Instant toInstant = end.plusDays(1).atStartOfDay(LUANDA).toInstant();
		return switch (kind) {
			case DELIVERIES -> deliveries(fromInstant, toInstant, status, range);
			case FINANCIAL -> financial(fromInstant, toInstant, status, range);
			case PAYABLES -> payables(start, end, status, range);
			case CLIENTS -> clients(status);
			case BOTTLES -> bottles();
		};
	}

	private ReportTable deliveries(Instant from, Instant to, String status, String range) {
		Map<UUID, Order> orders = byId(orderRepository.findAll(), Order::getId);
		Map<UUID, Client> clients = byId(clientRepository.findAll(), Client::getId);
		Map<UUID, User> users = byId(userRepository.findAll(), User::getId);
		Map<UUID, BigDecimal> collected = new HashMap<>();
		for (FinanceMovement m : movementRepository.findAll()) {
			if (m.getDeliveryId() != null && m.getMovementType() == MovementType.ENTRADA) {
				collected.merge(m.getDeliveryId(), m.getAmount(), BigDecimal::add);
			}
		}
		List<List<String>> rows = new ArrayList<>();
		Map<String, Integer> byStatus = new LinkedHashMap<>();
		BigDecimal total = BigDecimal.ZERO;
		List<Delivery> list = deliveryRepository.findAll().stream()
				.filter(d -> inRange(d.getScheduledFor(), from, to))
				.filter(d -> status == null || status.isBlank() || d.getStatus().name().equalsIgnoreCase(status))
				.sorted(Comparator.comparing(Delivery::getScheduledFor))
				.toList();
		for (Delivery d : list) {
			Order order = orders.get(d.getOrderId());
			Client client = order == null ? null : clients.get(order.getClientId());
			User courier = d.getCourierId() == null ? null : users.get(d.getCourierId());
			BigDecimal amount = collected.getOrDefault(d.getId(), BigDecimal.ZERO);
			total = total.add(amount);
			byStatus.merge(d.getStatus().name(), 1, Integer::sum);
			rows.add(List.of(d.getCode(), DATE_TIME.format(d.getScheduledFor()),
					client == null ? "" : client.getName(), courier == null ? "Por atribuir" : courier.getFullName(),
					d.getStatus().name(), d.getCompletedAt() == null ? "" : DATE_TIME.format(d.getCompletedAt()),
					Objects.toString(d.getFailureReason(), ""), money(amount)));
		}
		Map<String, String> totals = new LinkedHashMap<>();
		totals.put("Entregas", String.valueOf(list.size()));
		byStatus.forEach((k, v) -> totals.put(k, String.valueOf(v)));
		totals.put("Valor cobrado", money(total));
		return new ReportTable("Relatório de entregas", range,
				List.of("Código", "Agendada", "Cliente", "Entregador", "Estado", "Concluída", "Motivo", "Cobrado"),
				rows, totals);
	}

	private ReportTable financial(Instant from, Instant to, String type, String range) {
		Map<UUID, FinanceCategory> categories = byId(categoryRepository.findAll(), FinanceCategory::getId);
		List<FinanceMovement> list = movementRepository.findAll().stream()
				.filter(m -> inRange(m.getOccurredAt(), from, to))
				.filter(m -> type == null || type.isBlank() || m.getMovementType().name().equalsIgnoreCase(type))
				.sorted(Comparator.comparing(FinanceMovement::getOccurredAt))
				.toList();
		BigDecimal in = BigDecimal.ZERO;
		BigDecimal out = BigDecimal.ZERO;
		List<List<String>> rows = new ArrayList<>();
		for (FinanceMovement m : list) {
			if (m.getMovementType() == MovementType.ENTRADA) {
				in = in.add(m.getAmount());
			}
			else {
				out = out.add(m.getAmount());
			}
			FinanceCategory category = categories.get(m.getCategoryId());
			rows.add(List.of(DATE_TIME.format(m.getOccurredAt()), m.getMovementType().name(),
					category == null ? "" : category.getName(), m.getDescription(), m.getPaymentMethod().name(),
					Objects.toString(m.getReference(), ""),
					(m.getMovementType() == MovementType.ENTRADA ? "" : "-") + money(m.getAmount())));
		}
		Map<String, String> totals = new LinkedHashMap<>();
		totals.put("Entradas", money(in));
		totals.put("Saídas", money(out));
		totals.put("Saldo do período", money(in.subtract(out)));
		return new ReportTable("Relatório financeiro", range,
				List.of("Data", "Tipo", "Categoria", "Descrição", "Forma", "Referência", "Valor"), rows, totals);
	}

	private ReportTable payables(LocalDate from, LocalDate to, String status, String range) {
		Map<UUID, Payable> payables = byId(payableRepository.findAll(), Payable::getId);
		List<PayableOccurrence> list = occurrenceRepository.findAll().stream()
				.filter(o -> !o.getDueDate().isBefore(from) && !o.getDueDate().isAfter(to))
				.filter(o -> status == null || status.isBlank() || o.getStatus().name().equalsIgnoreCase(status))
				.sorted(Comparator.comparing(PayableOccurrence::getDueDate))
				.toList();
		BigDecimal expected = BigDecimal.ZERO;
		BigDecimal paid = BigDecimal.ZERO;
		List<List<String>> rows = new ArrayList<>();
		for (PayableOccurrence o : list) {
			Payable p = payables.get(o.getPayableId());
			expected = expected.add(o.getExpectedAmount());
			paid = paid.add(o.getPaidAmount());
			BigDecimal outstanding = o.getExpectedAmount().subtract(o.getPaidAmount()).max(BigDecimal.ZERO);
			rows.add(List.of(p == null ? "" : p.getName(), p == null ? "" : p.getPayee(), o.getPeriod(),
					o.getDueDate().format(DateTimeFormatter.ofPattern("dd/MM/yyyy")), money(o.getExpectedAmount()),
					money(o.getPaidAmount()), money(outstanding), o.getStatus().name()));
		}
		Map<String, String> totals = new LinkedHashMap<>();
		totals.put("Previsto", money(expected));
		totals.put("Pago", money(paid));
		totals.put("Em falta", money(expected.subtract(paid).max(BigDecimal.ZERO)));
		return new ReportTable("Relatório de contas a pagar", range,
				List.of("Conta", "Beneficiário", "Período", "Vencimento", "Previsto", "Pago", "Em falta", "Estado"),
				rows, totals);
	}

	private ReportTable clients(String status) {
		List<Client> list = clientRepository.findAll().stream()
				.filter(c -> status == null || status.isBlank() || c.getStatus().name().equalsIgnoreCase(status))
				.sorted(Comparator.comparing(Client::getName, String.CASE_INSENSITIVE_ORDER))
				.toList();
		List<List<String>> rows = new ArrayList<>();
		for (Client c : list) {
			rows.add(List.of(c.getCode(), c.getName(), c.getPhone(), c.getBlock(),
					Objects.toString(c.getLocationReference(), ""), c.getStatus().name(), c.getSource().name(),
					DATE.format(c.getCreatedAt())));
		}
		Map<String, String> totals = new LinkedHashMap<>();
		totals.put("Clientes", String.valueOf(list.size()));
		list.stream().collect(Collectors.groupingBy(c -> c.getStatus().name(), LinkedHashMap::new,
				Collectors.counting())).forEach((k, v) -> totals.put(k, String.valueOf(v)));
		return new ReportTable("Relatório de clientes", "Todos os clientes registados",
				List.of("Código", "Nome", "Telefone", "Quadra", "Referência", "Estado", "Origem", "Registo"), rows,
				totals);
	}

	private ReportTable bottles() {
		Map<UUID, Client> clients = byId(clientRepository.findAll(), Client::getId);
		Map<UUID, User> users = byId(userRepository.findAll(), User::getId);
		List<List<String>> rows = new ArrayList<>();
		long total = 0;
		for (BottleBalanceResponse b : bottleService.balances()) {
			String holder = switch (b.holderType()) {
				case ARMAZEM -> "Armazém";
				case ENTREGADOR -> users.containsKey(b.holderId()) ? users.get(b.holderId()).getFullName() : "Entregador";
				case CLIENTE -> clients.containsKey(b.holderId()) ? clients.get(b.holderId()).getName() : "Cliente";
				case NENHUM -> "Sem detentor";
			};
			total += b.quantity();
			rows.add(List.of(b.holderType().name(), holder, b.bottleTypeName(), b.physicalState().name(),
					String.valueOf(b.quantity())));
		}
		return new ReportTable("Relatório de garrafões", "Posse atual por detentor e estado",
				List.of("Tipo de detentor", "Detentor", "Tipo de garrafão", "Estado", "Quantidade"), rows,
				Map.of("Garrafões", String.valueOf(total)));
	}

	private static boolean inRange(Instant at, Instant from, Instant to) {
		return at != null && !at.isBefore(from) && at.isBefore(to);
	}

	private static <T> Map<UUID, T> byId(List<T> items, Function<T, UUID> id) {
		Map<UUID, T> map = new HashMap<>();
		for (T item : items) {
			map.put(id.apply(item), item);
		}
		return map;
	}

	static String money(BigDecimal value) {
		NumberFormat format = NumberFormat.getNumberInstance(Locale.forLanguageTag("pt-PT"));
		format.setMinimumFractionDigits(2);
		format.setMaximumFractionDigits(2);
		return format.format(value);
	}
}
