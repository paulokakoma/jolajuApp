package com.jolaju.backend.finance;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.time.YearMonth;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import com.jolaju.backend.client.ClientRepository;
import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.common.api.PageResponse;
import com.jolaju.backend.delivery.DeliveryRepository;
import com.jolaju.backend.event.EventRecorder;
import com.jolaju.backend.finance.dto.FinanceCategoryRequest;
import com.jolaju.backend.finance.dto.FinanceCategoryResponse;
import com.jolaju.backend.finance.dto.FinanceCategoryUpdateRequest;
import com.jolaju.backend.finance.dto.FinanceMovementRequest;
import com.jolaju.backend.finance.dto.FinanceMovementResponse;
import com.jolaju.backend.finance.dto.FinanceSummaryResponse;
import com.jolaju.backend.finance.dto.PayOccurrenceRequest;
import com.jolaju.backend.finance.dto.PayOccurrenceResponse;
import com.jolaju.backend.finance.dto.PayableDetailResponse;
import com.jolaju.backend.finance.dto.PayableOccurrenceResponse;
import com.jolaju.backend.finance.dto.PayableRequest;
import com.jolaju.backend.finance.dto.PayableResponse;
import com.jolaju.backend.finance.dto.ReverseFinanceMovementRequest;
import com.jolaju.backend.order.OrderRepository;
import com.jolaju.backend.security.AuthenticatedUser;
import com.jolaju.backend.sync.SyncChangeRecorder;
import jakarta.persistence.criteria.Subquery;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

@Service
public class FinanceService {

	private static final int MAX_OCCURRENCE_MONTHS = 12;

	private final FinanceCategoryRepository categoryRepository;
	private final FinanceMovementRepository movementRepository;
	private final PayableRepository payableRepository;
	private final PayableOccurrenceRepository occurrenceRepository;
	private final ClientRepository clientRepository;
	private final OrderRepository orderRepository;
	private final DeliveryRepository deliveryRepository;
	private final EventRecorder eventRecorder;
	private final SyncChangeRecorder changeRecorder;

	public FinanceService(FinanceCategoryRepository categoryRepository, FinanceMovementRepository movementRepository,
			PayableRepository payableRepository, PayableOccurrenceRepository occurrenceRepository,
			ClientRepository clientRepository, OrderRepository orderRepository,
			DeliveryRepository deliveryRepository, EventRecorder eventRecorder,
			SyncChangeRecorder changeRecorder) {
		this.categoryRepository = categoryRepository;
		this.movementRepository = movementRepository;
		this.payableRepository = payableRepository;
		this.occurrenceRepository = occurrenceRepository;
		this.clientRepository = clientRepository;
		this.orderRepository = orderRepository;
		this.deliveryRepository = deliveryRepository;
		this.eventRecorder = eventRecorder;
		this.changeRecorder = changeRecorder;
	}

	// ---------------------------------------------------------------- categorias

	@Transactional
	public FinanceCategoryResponse createCategory(FinanceCategoryRequest request, AuthenticatedUser actor,
			String deviceId) {
		String name = request.name().trim();
		MovementType type = request.type();
		categoryRepository.findByNameIgnoreCaseAndType(name, type).ifPresent(existing -> {
			throw ApiException.conflict("CATEGORY_EXISTS", "Já existe uma categoria com este nome e tipo.");
		});
		Instant now = Instant.now();
		FinanceCategory category = categoryRepository.save(new FinanceCategory(UUID.randomUUID(), name, type,
				request.active() == null || request.active(), now));
		record(actor, deviceId, "FINANCE_CATEGORY_CREATED", category.getId(),
				Map.of("categoryId", category.getId(), "name", name, "type", type.name()));
		changeRecorder.record("FINANCE_CATEGORY", category.getId(), "CREATED",
				FinanceCategoryResponse.from(category), actor == null ? null : actor.id(), deviceId);
		return FinanceCategoryResponse.from(category);
	}

	/** Criada ou alterada offline: o id vem do dispositivo. */
	@Transactional
	public FinanceCategoryResponse upsertCategory(UUID id, String name, MovementType type, boolean active,
			AuthenticatedUser actor, String deviceId) {
		if (categoryRepository.existsById(id)) {
			return updateCategory(id, new FinanceCategoryUpdateRequest(name, type, active), actor, deviceId);
		}
		FinanceCategory existing = categoryRepository.findByNameIgnoreCaseAndType(name.trim(), type).orElse(null);
		if (existing != null) {
			return FinanceCategoryResponse.from(existing);
		}
		Instant now = Instant.now();
		FinanceCategory category = categoryRepository.save(new FinanceCategory(id, name.trim(), type, active, now));
		record(actor, deviceId, "FINANCE_CATEGORY_CREATED", category.getId(),
				Map.of("categoryId", category.getId(), "name", category.getName(), "type", type.name()));
		changeRecorder.record("FINANCE_CATEGORY", category.getId(), "CREATED",
				FinanceCategoryResponse.from(category), actor == null ? null : actor.id(), deviceId);
		return FinanceCategoryResponse.from(category);
	}

	@Transactional(readOnly = true)
	public List<FinanceCategoryResponse> listCategories(MovementType type, Boolean active) {
		return categoryRepository.findAll(Sort.by(Sort.Direction.ASC, "name")).stream()
				.filter(category -> type == null || category.getType() == type)
				.filter(category -> active == null || category.isActive() == active)
				.map(FinanceCategoryResponse::from)
				.toList();
	}

	@Transactional
	public FinanceCategoryResponse updateCategory(UUID id, FinanceCategoryUpdateRequest request,
			AuthenticatedUser actor, String deviceId) {
		FinanceCategory category = findCategory(id);
		String name = request.name() == null ? category.getName() : request.name().trim();
		MovementType type = request.type() == null ? category.getType() : request.type();
		boolean active = request.active() == null ? category.isActive() : request.active();
		if (!name.equalsIgnoreCase(category.getName()) || type != category.getType()) {
			categoryRepository.findByNameIgnoreCaseAndType(name, type).ifPresent(existing -> {
				if (!existing.getId().equals(category.getId())) {
					throw ApiException.conflict("CATEGORY_EXISTS", "Já existe uma categoria com este nome e tipo.");
				}
			});
		}
		category.update(name, type, active, Instant.now());
		categoryRepository.save(category);
		record(actor, deviceId, "FINANCE_CATEGORY_UPDATED", category.getId(),
				Map.of("categoryId", category.getId(), "name", name, "type", type.name(), "active", active));
		changeRecorder.record("FINANCE_CATEGORY", category.getId(), "UPDATED",
				FinanceCategoryResponse.from(category), actor == null ? null : actor.id(), deviceId);
		return FinanceCategoryResponse.from(category);
	}

	// ---------------------------------------------------------------- movimentos

	@Transactional
	public FinanceMovementResponse createMovement(FinanceMovementRequest request, AuthenticatedUser actor,
			String deviceId) {
		FinanceCategory category = findCategory(request.categoryId());
		if (category.getType() != request.movementType()) {
			throw ApiException.badRequest("CATEGORY_TYPE_MISMATCH",
					"O tipo da categoria não corresponde ao tipo do movimento.");
		}
		if (!category.isActive()) {
			throw ApiException.badRequest("CATEGORY_INACTIVE", "A categoria está inativa.");
		}
		if (actor != null && actor.hasRole("COURIER") && !actor.hasAnyRole("ADMIN", "MANAGER", "FINANCE")) {
			if (request.movementType() != MovementType.ENTRADA || request.deliveryId() == null) {
				throw ApiException.forbidden("COURIER_PAYMENT_ONLY",
						"O entregador apenas pode registar entradas de pagamento de entregas.");
			}
		}
		validateMovementLinks(request);
		if (request.payableOccurrenceId() != null) {
			PayableOccurrence occurrence = findOccurrence(request.payableOccurrenceId());
			if (occurrence.getStatus() == PayableOccurrenceStatus.PAGA
					|| occurrence.getStatus() == PayableOccurrenceStatus.CANCELADA) {
				throw ApiException.badRequest("OCCURRENCE_NOT_PAYABLE", "A ocorrência não pode ser paga.");
			}
		}
		Instant now = Instant.now();
		Instant occurredAt = request.occurredAt() == null ? now : request.occurredAt();
		FinanceMovement movement = movementRepository.save(new FinanceMovement(UUID.randomUUID(),
				request.movementType(), request.amount(), occurredAt, category.getId(),
				request.description().trim(), request.paymentMethod(), trim(request.reference()),
				actor == null ? null : actor.id(), request.clientId(), request.orderId(),
				request.deliveryId(), request.payableOccurrenceId(), null, deviceId,
				Boolean.TRUE.equals(request.createdOffline()), now));
		record(actor, deviceId, "FINANCE_MOVEMENT_CREATED", movement.getId(), Map.of(
				"movementId", movement.getId(), "type", movement.getMovementType().name(),
				"amount", movement.getAmount().toPlainString(), "categoryId", category.getId()));
		changeRecorder.record("FINANCIAL_MOVEMENT", movement.getId(), "CREATED",
				FinanceMovementResponse.from(movement), actor == null ? null : actor.id(), deviceId);
		return FinanceMovementResponse.from(movement);
	}

	@Transactional(readOnly = true)
	public PageResponse<FinanceMovementResponse> listMovements(MovementType type, UUID categoryId, UUID clientId,
			UUID deliveryId, UUID payableId, Instant from, Instant to, String query, Pageable pageable) {
		Specification<FinanceMovement> spec = (root, criteriaQuery, cb) -> cb.conjunction();
		if (type != null) {
			spec = spec.and((root, criteriaQuery, cb) -> cb.equal(root.get("movementType"), type));
		}
		if (categoryId != null) {
			spec = spec.and((root, criteriaQuery, cb) -> cb.equal(root.get("categoryId"), categoryId));
		}
		if (clientId != null) {
			spec = spec.and((root, criteriaQuery, cb) -> cb.equal(root.get("clientId"), clientId));
		}
		if (deliveryId != null) {
			spec = spec.and((root, criteriaQuery, cb) -> cb.equal(root.get("deliveryId"), deliveryId));
		}
		if (payableId != null) {
			List<UUID> occurrenceIds = occurrenceRepository.findByPayableIdOrderByDueDateDesc(payableId).stream()
					.map(PayableOccurrence::getId).toList();
			if (occurrenceIds.isEmpty()) {
				return PageResponse.from(Page.<FinanceMovementResponse>empty(pageable));
			}
			spec = spec.and((root, criteriaQuery, cb) -> root.get("payableOccurrenceId").in(occurrenceIds));
		}
		if (from != null) {
			spec = spec.and((root, criteriaQuery, cb) -> cb.greaterThanOrEqualTo(root.get("occurredAt"), from));
		}
		if (to != null) {
			spec = spec.and((root, criteriaQuery, cb) -> cb.lessThan(root.get("occurredAt"), to));
		}
		if (StringUtils.hasText(query)) {
			String pattern = "%" + query.trim().toLowerCase() + "%";
			spec = spec.and((root, criteriaQuery, cb) -> cb.like(cb.lower(root.get("description")), pattern));
		}
		Page<FinanceMovementResponse> page = movementRepository.findAll(spec, pageable)
				.map(FinanceMovementResponse::from);
		return PageResponse.from(page);
	}

	@Transactional(readOnly = true)
	public FinanceMovementResponse getMovement(UUID id) {
		return FinanceMovementResponse.from(findMovement(id));
	}

	@Transactional
	public FinanceMovementResponse reverseMovement(UUID id, ReverseFinanceMovementRequest request,
			AuthenticatedUser actor, String deviceId) {
		FinanceMovement original = findMovement(id);
		if (original.getReversedMovementId() != null) {
			throw ApiException.conflict("MOVEMENT_IS_REVERSAL", "Um estorno não pode ser estornado.");
		}
		if (movementRepository.existsByReversedMovementId(id)) {
			throw ApiException.conflict("MOVEMENT_ALREADY_REVERSED", "O movimento já foi estornado.");
		}
		Instant now = Instant.now();
		MovementType opposite = original.getMovementType() == MovementType.ENTRADA
				? MovementType.SAIDA : MovementType.ENTRADA;
		String description = "Estorno: " + original.getDescription() + " — " + request.reason().trim();
		FinanceMovement reversal = movementRepository.save(new FinanceMovement(UUID.randomUUID(), opposite,
				original.getAmount(), now, original.getCategoryId(), description,
				original.getPaymentMethod(), original.getReference(),
				actor == null ? null : actor.id(), original.getClientId(), original.getOrderId(),
				original.getDeliveryId(), original.getPayableOccurrenceId(), original.getId(), deviceId,
				false, now));
		if (original.getPayableOccurrenceId() != null) {
			PayableOccurrence occurrence = findOccurrence(original.getPayableOccurrenceId());
			occurrence.reopen(now);
			occurrenceRepository.save(occurrence);
		}
		record(actor, deviceId, "FINANCE_MOVEMENT_REVERSED", reversal.getId(), Map.of(
				"movementId", reversal.getId(), "reversedMovementId", original.getId(),
				"reason", request.reason().trim()));
		changeRecorder.record("FINANCIAL_MOVEMENT", reversal.getId(), "CREATED",
				FinanceMovementResponse.from(reversal), actor == null ? null : actor.id(), deviceId);
		if (original.getPayableOccurrenceId() != null) {
			occurrenceRepository.findById(original.getPayableOccurrenceId()).ifPresent(occurrence ->
					changeRecorder.record("PAYABLE_OCCURRENCE", occurrence.getId(), "UPDATED",
							PayableOccurrenceResponse.from(occurrence), actor == null ? null : actor.id(),
							deviceId));
		}
		return FinanceMovementResponse.from(reversal);
	}

	// ---------------------------------------------------------------- contas a pagar

	@Transactional
	public PayableDetailResponse createPayable(PayableRequest request, AuthenticatedUser actor, String deviceId) {
		validatePayable(request);
		Instant now = Instant.now();
		Payable payable = payableRepository.save(new Payable(UUID.randomUUID(), request.name().trim(),
				request.payee().trim(), request.categoryId(), request.payableType(),
				request.estimatedAmount(), request.fixedAmount(), request.dueDay(), request.alertDay(),
				request.alertDaysBefore(), request.recurrence(), request.startDate(), request.endDate(),
				request.responsibleId(), trim(request.notes()), now));
		List<PayableOccurrence> occurrences = generateOccurrences(payable, now);
		record(actor, deviceId, "PAYABLE_CREATED", payable.getId(), Map.of(
				"payableId", payable.getId(), "name", payable.getName(),
				"occurrences", occurrences.size()));
		PayableDetailResponse detail = detail(payable);
		changeRecorder.record("PAYABLE", payable.getId(), "CREATED", detail.payable(),
				actor == null ? null : actor.id(), deviceId);
		for (PayableOccurrenceResponse occurrence : detail.occurrences()) {
			changeRecorder.record("PAYABLE_OCCURRENCE", occurrence.id(), "CREATED", occurrence,
					actor == null ? null : actor.id(), deviceId);
		}
		return detail;
	}

	@Transactional(readOnly = true)
	public PageResponse<PayableResponse> listPayables(PayableOccurrenceStatus status, UUID responsibleUserId,
			PayableType type, String query, Boolean active, Pageable pageable) {
		Specification<Payable> spec = (root, criteriaQuery, cb) -> cb.conjunction();
		if (responsibleUserId != null) {
			spec = spec.and((root, criteriaQuery, cb) -> cb.equal(root.get("responsibleId"), responsibleUserId));
		}
		if (type != null) {
			spec = spec.and((root, criteriaQuery, cb) -> cb.equal(root.get("payableType"), type));
		}
		if (active != null) {
			spec = spec.and((root, criteriaQuery, cb) -> cb.equal(root.get("active"), active));
		}
		if (status != null) {
			spec = spec.and((root, criteriaQuery, cb) -> {
				Subquery<UUID> subquery = criteriaQuery.subquery(UUID.class);
				var occurrence = subquery.from(PayableOccurrence.class);
				subquery.select(occurrence.get("payableId"))
						.where(cb.equal(occurrence.get("status"), status));
				return root.get("id").in(subquery);
			});
		}
		if (StringUtils.hasText(query)) {
			String pattern = "%" + query.trim().toLowerCase() + "%";
			spec = spec.and((root, criteriaQuery, cb) -> cb.or(
					cb.like(cb.lower(root.get("name")), pattern),
					cb.like(cb.lower(root.get("payee")), pattern)));
		}
		Page<PayableResponse> page = payableRepository.findAll(spec, pageable).map(PayableResponse::from);
		return PageResponse.from(page);
	}

	@Transactional(readOnly = true)
	public PayableDetailResponse getPayable(UUID id) {
		return detail(findPayable(id));
	}

	@Transactional
	public PayableDetailResponse updatePayable(UUID id, PayableRequest request, AuthenticatedUser actor,
			String deviceId) {
		validatePayable(request);
		Payable payable = findPayable(id);
		Instant now = Instant.now();
		payable.update(request.name().trim(), request.payee().trim(), request.categoryId(),
				request.payableType(), request.estimatedAmount(), request.fixedAmount(), request.dueDay(),
				request.alertDay(), request.alertDaysBefore(), request.recurrence(), request.startDate(),
				request.endDate(), request.responsibleId(), trim(request.notes()), now);
		payableRepository.save(payable);
		LocalDate today = today();
		List<PayableOccurrence> future = occurrenceRepository.findByPayableIdOrderByDueDateDesc(id).stream()
				.filter(occurrence -> occurrence.getStatus() == PayableOccurrenceStatus.PENDENTE
						|| occurrence.getStatus() == PayableOccurrenceStatus.A_VENCER)
				.filter(occurrence -> !occurrence.getDueDate().isBefore(today))
				.toList();
		for (PayableOccurrence occurrence : future) {
			occurrence.reschedule(dueDate(payable, occurrence.getPeriod()),
					alertDate(payable, dueDate(payable, occurrence.getPeriod())),
					expectedAmount(payable), now);
			occurrenceRepository.save(occurrence);
		}
		generateOccurrences(payable, now);
		record(actor, deviceId, "PAYABLE_UPDATED", payable.getId(),
				Map.of("payableId", payable.getId(), "name", payable.getName()));
		PayableDetailResponse detail = detail(payable);
		changeRecorder.record("PAYABLE", payable.getId(), "UPDATED", detail.payable(),
				actor == null ? null : actor.id(), deviceId);
		for (PayableOccurrenceResponse occurrence : detail.occurrences()) {
			changeRecorder.record("PAYABLE_OCCURRENCE", occurrence.id(), "UPDATED", occurrence,
					actor == null ? null : actor.id(), deviceId);
		}
		return detail;
	}

	@Transactional
	public PayableResponse cancelPayable(UUID id, String reason, AuthenticatedUser actor, String deviceId) {
		Payable payable = findPayable(id);
		if (!payable.isActive()) {
			throw ApiException.conflict("PAYABLE_ALREADY_CANCELLED", "A conta já está cancelada.");
		}
		Instant now = Instant.now();
		LocalDate today = today();
		List<PayableOccurrence> occurrences = occurrenceRepository.findByPayableIdOrderByDueDateDesc(id);
		for (PayableOccurrence occurrence : occurrences) {
			boolean unpaid = occurrence.getStatus() == PayableOccurrenceStatus.PENDENTE
					|| occurrence.getStatus() == PayableOccurrenceStatus.A_VENCER;
			if (unpaid && !occurrence.getDueDate().isBefore(today)) {
				occurrence.markCancelled(reason.trim(), now);
				occurrenceRepository.save(occurrence);
			}
		}
		payable.deactivate(now);
		payableRepository.save(payable);
		record(actor, deviceId, "PAYABLE_CANCELLED", payable.getId(),
				Map.of("payableId", payable.getId(), "reason", reason.trim()));
		PayableResponse response = PayableResponse.from(payable);
		changeRecorder.record("PAYABLE", payable.getId(), "UPDATED", response,
				actor == null ? null : actor.id(), deviceId);
		for (PayableOccurrence occurrence : occurrences) {
			if (occurrence.getStatus() == PayableOccurrenceStatus.CANCELADA) {
				changeRecorder.record("PAYABLE_OCCURRENCE", occurrence.getId(), "UPDATED",
						PayableOccurrenceResponse.from(occurrence), actor == null ? null : actor.id(),
						deviceId);
			}
		}
		return response;
	}

	@Transactional(readOnly = true)
	public List<PayableOccurrenceResponse> listOccurrences(UUID payableId, PayableOccurrenceStatus status,
			LocalDate from, LocalDate to) {
		findPayable(payableId);
		return occurrenceRepository.findByPayableIdOrderByDueDateDesc(payableId).stream()
				.filter(occurrence -> status == null || occurrence.getStatus() == status)
				.filter(occurrence -> from == null || !occurrence.getDueDate().isBefore(from))
				.filter(occurrence -> to == null || !occurrence.getDueDate().isAfter(to))
				.map(PayableOccurrenceResponse::from)
				.toList();
	}

	/**
	 * Prestações de todas as contas, com o nome da conta e o beneficiário, para
	 * as listas "a pagar" das apps. Por omissão devolve as que estão em aberto.
	 */
	@Transactional(readOnly = true)
	public List<OpenOccurrenceView> listAllOccurrences(List<PayableOccurrenceStatus> statuses) {
		List<PayableOccurrenceStatus> wanted = statuses == null || statuses.isEmpty()
				? List.of(PayableOccurrenceStatus.PENDENTE, PayableOccurrenceStatus.A_VENCER,
						PayableOccurrenceStatus.VENCIDA)
				: statuses;
		java.util.Map<UUID, Payable> payables = new java.util.HashMap<>();
		return occurrenceRepository.findByStatusInOrderByDueDateAsc(wanted).stream()
				.map(o -> {
					Payable payable = payables.computeIfAbsent(o.getPayableId(), this::findPayable);
					return new OpenOccurrenceView(PayableOccurrenceResponse.from(o), payable.getName(),
							payable.getPayee());
				})
				.toList();
	}

	public record OpenOccurrenceView(PayableOccurrenceResponse occurrence, String payableName, String payee) {}

	@Transactional
	public PayOccurrenceResponse payOccurrence(UUID id, PayOccurrenceRequest request, AuthenticatedUser actor,
			String deviceId) {
		PayableOccurrence occurrence = findOccurrence(id);
		if (occurrence.getStatus() == PayableOccurrenceStatus.PAGA
				|| occurrence.getStatus() == PayableOccurrenceStatus.CANCELADA) {
			throw ApiException.badRequest("OCCURRENCE_NOT_PAYABLE", "A ocorrência não pode ser paga.");
		}
		Payable payable = findPayable(occurrence.getPayableId());
		BigDecimal remaining = occurrence.getExpectedAmount().subtract(occurrence.getPaidAmount());
		if (request.amount().compareTo(remaining) > 0) {
			throw ApiException.badRequest("INVALID_PAYMENT_AMOUNT",
					"O valor excede o montante em falta da ocorrência.");
		}
		Instant now = Instant.now();
		Instant paidAt = request.paidAt() == null ? now : request.paidAt();
		BigDecimal newPaid = occurrence.getPaidAmount().add(request.amount());
		PayableOccurrenceStatus newStatus = newPaid.compareTo(occurrence.getExpectedAmount()) >= 0
				? PayableOccurrenceStatus.PAGA
				: (occurrence.getDueDate().isBefore(today())
						? PayableOccurrenceStatus.VENCIDA : PayableOccurrenceStatus.PENDENTE);
		occurrence.pay(request.amount(), paidAt, newStatus, now);
		occurrenceRepository.save(occurrence);

		FinanceMovement movement = movementRepository.save(new FinanceMovement(UUID.randomUUID(),
				MovementType.SAIDA, request.amount(), paidAt, payable.getCategoryId(),
				"Pagamento conta a pagar: " + payable.getName(), request.paymentMethod(),
				trim(request.reference()), actor == null ? null : actor.id(), null, null, null,
				occurrence.getId(), null, deviceId, false, now));
		record(actor, deviceId, "PAYABLE_PAID", occurrence.getId(), Map.of(
				"occurrenceId", occurrence.getId(), "payableId", payable.getId(),
				"amount", request.amount().toPlainString(), "movementId", movement.getId()));
		PayableOccurrenceResponse occurrenceView = PayableOccurrenceResponse.from(occurrence);
		FinanceMovementResponse movementView = FinanceMovementResponse.from(movement);
		changeRecorder.record("PAYABLE_OCCURRENCE", occurrence.getId(), "UPDATED", occurrenceView,
				actor == null ? null : actor.id(), deviceId);
		changeRecorder.record("FINANCIAL_MOVEMENT", movement.getId(), "CREATED", movementView,
				actor == null ? null : actor.id(), deviceId);
		return new PayOccurrenceResponse(occurrenceView, movementView);
	}

	@Transactional
	public PayableOccurrenceResponse cancelOccurrence(UUID id, String reason, AuthenticatedUser actor,
			String deviceId) {
		PayableOccurrence occurrence = findOccurrence(id);
		if (occurrence.getStatus() == PayableOccurrenceStatus.PAGA) {
			throw ApiException.badRequest("OCCURRENCE_ALREADY_PAID",
					"Uma ocorrência paga não pode ser cancelada; use estorno.");
		}
		if (occurrence.getStatus() == PayableOccurrenceStatus.CANCELADA) {
			throw ApiException.conflict("OCCURRENCE_ALREADY_CANCELLED", "A ocorrência já está cancelada.");
		}
		Instant now = Instant.now();
		occurrence.markCancelled(reason.trim(), now);
		occurrenceRepository.save(occurrence);
		record(actor, deviceId, "PAYABLE_OCCURRENCE_CANCELLED", occurrence.getId(),
				Map.of("occurrenceId", occurrence.getId(), "reason", reason.trim()));
		PayableOccurrenceResponse response = PayableOccurrenceResponse.from(occurrence);
		changeRecorder.record("PAYABLE_OCCURRENCE", occurrence.getId(), "UPDATED", response,
				actor == null ? null : actor.id(), deviceId);
		return response;
	}

	// ---------------------------------------------------------------- resumo

	@Transactional(readOnly = true)
	public FinanceSummaryResponse summary(Instant from, Instant to) {
		Instant end = to == null ? Instant.now() : to;
		Instant start = from == null
				? end.atZone(ZoneOffset.UTC).withDayOfMonth(1).toLocalDate().atStartOfDay().toInstant(ZoneOffset.UTC)
				: from;
		if (!start.isBefore(end)) {
			throw ApiException.badRequest("INVALID_PERIOD", "O início do período deve ser anterior ao fim.");
		}
		BigDecimal totalIn = movementRepository.sumByTypeBetween(MovementType.ENTRADA, start, end);
		BigDecimal totalOut = movementRepository.sumByTypeBetween(MovementType.SAIDA, start, end);
		Map<UUID, FinanceCategory> categories = new HashMap<>();
		categoryRepository.findAllById(movementRepository.sumByCategoryBetween(start, end).stream()
				.map(row -> (UUID) row[0]).toList()).forEach(category -> categories.put(category.getId(), category));
		List<FinanceSummaryResponse.FinanceCategoryTotal> byCategory = new ArrayList<>();
		for (Object[] row : movementRepository.sumByCategoryBetween(start, end)) {
			UUID categoryId = (UUID) row[0];
			FinanceCategory category = categories.get(categoryId);
			byCategory.add(new FinanceSummaryResponse.FinanceCategoryTotal(categoryId,
					category == null ? null : category.getName(), (MovementType) row[1],
					(BigDecimal) row[2]));
		}
		return new FinanceSummaryResponse(start, end, totalIn, totalOut, totalIn.subtract(totalOut), byCategory);
	}

	// ---------------------------------------------------------------- auxiliares

	private void validateMovementLinks(FinanceMovementRequest request) {
		if (request.clientId() != null && !clientRepository.existsById(request.clientId())) {
			throw ApiException.notFound("CLIENT_NOT_FOUND", "Cliente não encontrado.");
		}
		if (request.orderId() != null && !orderRepository.existsById(request.orderId())) {
			throw ApiException.notFound("ORDER_NOT_FOUND", "Encomenda não encontrada.");
		}
		if (request.deliveryId() != null && !deliveryRepository.existsById(request.deliveryId())) {
			throw ApiException.notFound("DELIVERY_NOT_FOUND", "Entrega não encontrada.");
		}
	}

	private void validatePayable(PayableRequest request) {
		FinanceCategory category = findCategory(request.categoryId());
		if (category.getType() != MovementType.SAIDA) {
			throw ApiException.badRequest("CATEGORY_TYPE_MISMATCH",
					"A conta a pagar exige uma categoria de saída.");
		}
		if (request.recurrence() != PayableRecurrence.NENHUMA && request.endDate() != null
				&& request.endDate().isBefore(request.startDate())) {
			throw ApiException.badRequest("INVALID_PERIOD", "A data limite não pode ser anterior ao início.");
		}
		if (request.payableType() == PayableType.FIXA && request.fixedAmount() == null) {
			throw ApiException.badRequest("FIXED_AMOUNT_REQUIRED", "Uma conta fixa exige um valor fixo.");
		}
	}

	private FinanceCategory findCategory(UUID id) {
		return categoryRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("CATEGORY_NOT_FOUND", "Categoria não encontrada."));
	}

	private FinanceMovement findMovement(UUID id) {
		return movementRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("MOVEMENT_NOT_FOUND", "Movimento não encontrado."));
	}

	private Payable findPayable(UUID id) {
		return payableRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("PAYABLE_NOT_FOUND", "Conta a pagar não encontrada."));
	}

	private PayableOccurrence findOccurrence(UUID id) {
		return occurrenceRepository.findById(id).orElseThrow(
				() -> ApiException.notFound("OCCURRENCE_NOT_FOUND", "Ocorrência não encontrada."));
	}

	/**
	 * Gera as prestações em falta das contas recorrentes ativas (o horizonte
	 * avança com o tempo) e publica-as no change feed. Chamado pelo agendador.
	 */
	@Transactional
	public int extendRecurringOccurrences() {
		Instant now = Instant.now();
		int created = 0;
		for (Payable payable : payableRepository.findAll()) {
			if (!payable.isActive() || payable.getRecurrence() == PayableRecurrence.NENHUMA) {
				continue;
			}
			for (PayableOccurrence occurrence : generateOccurrences(payable, now)) {
				changeRecorder.record("PAYABLE_OCCURRENCE", occurrence.getId(), "CREATED",
						PayableOccurrenceResponse.from(occurrence), null, "scheduler");
				created++;
			}
		}
		return created;
	}

	private List<PayableOccurrence> generateOccurrences(Payable payable, Instant now) {
		List<PayableOccurrence> created = new ArrayList<>();
		LocalDate today = today();
		for (String period : periods(payable)) {
			if (occurrenceRepository.existsByPayableIdAndPeriod(payable.getId(), period)) {
				continue;
			}
			LocalDate due = dueDate(payable, period);
			if (due.isBefore(payable.getStartDate())) {
				if (payable.getRecurrence() == PayableRecurrence.NENHUMA) {
					due = payable.getStartDate();
				}
				else {
					continue;
				}
			}
			if (payable.getEndDate() != null && due.isAfter(payable.getEndDate())) {
				break;
			}
			LocalDate alert = alertDate(payable, due);
			PayableOccurrenceStatus status = due.isBefore(today)
					? PayableOccurrenceStatus.VENCIDA
					: (alert.isBefore(today) ? PayableOccurrenceStatus.A_VENCER : PayableOccurrenceStatus.PENDENTE);
			created.add(occurrenceRepository.save(new PayableOccurrence(UUID.randomUUID(), payable.getId(),
					period, due, alert, expectedAmount(payable), status, now)));
		}
		return created;
	}

	private List<String> periods(Payable payable) {
		LocalDate start = payable.getStartDate().withDayOfMonth(1);
		// Sem data de fim, o horizonte avança com o tempo: há sempre prestações
		// geradas para os próximos MAX_OCCURRENCE_MONTHS meses.
		LocalDate thisMonth = today().withDayOfMonth(1);
		LocalDate end = payable.getEndDate() == null
				? (start.isAfter(thisMonth) ? start : thisMonth).plusMonths(MAX_OCCURRENCE_MONTHS)
				: payable.getEndDate().withDayOfMonth(1);
		int step = switch (payable.getRecurrence()) {
			case MENSAL -> 1;
			case TRIMESTRAL -> 3;
			case SEMESTRAL -> 6;
			case ANUAL -> 12;
			case NENHUMA -> 0;
		};
		List<String> periods = new ArrayList<>();
		if (step == 0) {
			periods.add(YearMonth.from(start).toString());
			return periods;
		}
		for (LocalDate month = start; !month.isAfter(end); month = month.plusMonths(step)) {
			periods.add(YearMonth.from(month).toString());
		}
		return periods;
	}

	private LocalDate dueDate(Payable payable, String period) {
		YearMonth yearMonth = YearMonth.parse(period);
		return yearMonth.atDay(Math.min(payable.getDueDay(), yearMonth.lengthOfMonth()));
	}

	private LocalDate alertDate(Payable payable, LocalDate dueDate) {
		if (payable.getAlertDaysBefore() != null) {
			return dueDate.minusDays(payable.getAlertDaysBefore());
		}
		if (payable.getAlertDay() != null) {
			YearMonth yearMonth = YearMonth.from(dueDate);
			return yearMonth.atDay(Math.min(payable.getAlertDay(), yearMonth.lengthOfMonth()));
		}
		return dueDate.minusDays(3);
	}

	private BigDecimal expectedAmount(Payable payable) {
		return payable.getFixedAmount() == null ? payable.getEstimatedAmount() : payable.getFixedAmount();
	}

	private PayableDetailResponse detail(Payable payable) {
		List<PayableOccurrenceResponse> occurrences = occurrenceRepository
				.findByPayableIdOrderByDueDateDesc(payable.getId()).stream()
				.map(PayableOccurrenceResponse::from).toList();
		return new PayableDetailResponse(PayableResponse.from(payable), occurrences);
	}

	private LocalDate today() {
		return LocalDate.now(ZoneOffset.UTC);
	}

	private void record(AuthenticatedUser actor, String deviceId, String type, UUID aggregateId,
			Map<String, Object> payload) {
		eventRecorder.record(type, "FINANCE", aggregateId, actor, deviceId, new LinkedHashMap<>(payload));
	}

	private String trim(String value) {
		return StringUtils.hasText(value) ? value.trim() : null;
	}
}
