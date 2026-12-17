package com.jolaju.backend.delivery;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import com.jolaju.backend.bottle.BottleMovementType;
import com.jolaju.backend.bottle.BottleState;
import com.jolaju.backend.bottle.HolderType;
import com.jolaju.backend.bottle.dto.BottleMoveRequest;
import com.jolaju.backend.bottle.BottleService;
import com.jolaju.backend.client.Client;
import com.jolaju.backend.client.ClientRepository;
import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.common.api.PageResponse;
import com.jolaju.backend.delivery.dto.AssignCourierRequest;
import com.jolaju.backend.delivery.dto.DeliveryCompleteRequest;
import com.jolaju.backend.delivery.dto.DeliveryFailRequest;
import com.jolaju.backend.delivery.dto.DeliveryItemResponse;
import com.jolaju.backend.delivery.dto.DeliveryOccurrenceRequest;
import com.jolaju.backend.delivery.dto.DeliveryOccurrenceResponse;
import com.jolaju.backend.delivery.dto.DeliveryRequest;
import com.jolaju.backend.delivery.dto.DeliveryRescheduleRequest;
import com.jolaju.backend.delivery.dto.DeliveryResponse;
import com.jolaju.backend.delivery.dto.DeliveredItemRequest;
import com.jolaju.backend.event.EventRecorder;
import com.jolaju.backend.finance.FinanceCategory;
import com.jolaju.backend.finance.FinanceCategoryRepository;
import com.jolaju.backend.finance.FinanceMovement;
import com.jolaju.backend.finance.FinanceMovementRepository;
import com.jolaju.backend.finance.MovementType;
import com.jolaju.backend.finance.PaymentMethod;
import com.jolaju.backend.finance.dto.FinanceMovementResponse;
import com.jolaju.backend.order.Order;
import com.jolaju.backend.order.OrderItem;
import com.jolaju.backend.order.OrderItemRepository;
import com.jolaju.backend.order.OrderRepository;
import com.jolaju.backend.order.OrderStatus;
import com.jolaju.backend.security.AuthenticatedUser;
import com.jolaju.backend.sequence.CodeSequenceService;
import com.jolaju.backend.sync.SyncChangeRecorder;
import com.jolaju.backend.user.User;
import com.jolaju.backend.user.UserRepository;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

@Service
public class DeliveryService {

	private final DeliveryRepository deliveryRepository;
	private final DeliveryItemRepository itemRepository;
	private final DeliveryOccurrenceRepository occurrenceRepository;
	private final OrderRepository orderRepository;
	private final OrderItemRepository orderItemRepository;
	private final CodeSequenceService codeSequenceService;
	private final EventRecorder eventRecorder;
	private final BottleService bottleService;
	private final FinanceCategoryRepository financeCategoryRepository;
	private final FinanceMovementRepository financeMovementRepository;
	private final UserRepository userRepository;
	private final SyncChangeRecorder changeRecorder;

	private final DeliveryContext deliveryContext;

	private final ClientRepository clientRepository;

	public DeliveryService(DeliveryRepository deliveryRepository, DeliveryItemRepository itemRepository,
			DeliveryOccurrenceRepository occurrenceRepository, OrderRepository orderRepository,
			OrderItemRepository orderItemRepository, CodeSequenceService codeSequenceService,
			EventRecorder eventRecorder, BottleService bottleService,
			FinanceCategoryRepository financeCategoryRepository, FinanceMovementRepository financeMovementRepository,
			UserRepository userRepository, SyncChangeRecorder changeRecorder, DeliveryContext deliveryContext,
			ClientRepository clientRepository) {
		this.deliveryContext = deliveryContext;
		this.clientRepository = clientRepository;
		this.deliveryRepository = deliveryRepository;
		this.itemRepository = itemRepository;
		this.occurrenceRepository = occurrenceRepository;
		this.orderRepository = orderRepository;
		this.orderItemRepository = orderItemRepository;
		this.codeSequenceService = codeSequenceService;
		this.eventRecorder = eventRecorder;
		this.bottleService = bottleService;
		this.financeCategoryRepository = financeCategoryRepository;
		this.financeMovementRepository = financeMovementRepository;
		this.userRepository = userRepository;
		this.changeRecorder = changeRecorder;
	}

	@Transactional
	public DeliveryResponse create(DeliveryRequest request, AuthenticatedUser actor, String deviceId) {
		Order order = orderRepository.findById(request.orderId())
				.orElseThrow(() -> ApiException.notFound("ORDER_NOT_FOUND", "Encomenda não encontrada."));
		deliveryRepository.findByOrderId(order.getId()).ifPresent(d -> {
			throw ApiException.conflict("DELIVERY_ALREADY_EXISTS", "A encomenda já tem uma entrega associada.");
		});
		if (order.getStatus() == OrderStatus.CANCELADA || order.getStatus() == OrderStatus.CONCLUIDA) {
			throw ApiException.badRequest("INVALID_ORDER_STATUS", "Não é possível criar entrega para esta encomenda.");
		}
		validateCourier(request.courierId());
		Instant now = Instant.now();
		Delivery delivery = new Delivery(UUID.randomUUID(), codeSequenceService.nextDeliveryCode(), order.getId(),
				request.courierId(), DeliveryStatus.PENDENTE, request.scheduledFor(), trim(request.notes()), now);
		deliveryRepository.save(delivery);
		List<DeliveryItem> items = new ArrayList<>();
		for (OrderItem oi : orderItemRepository.findByOrder_Id(order.getId())) {
			items.add(new DeliveryItem(UUID.randomUUID(), delivery, oi.getId(), oi.getProductId(), oi.getDescription(), oi.getQuantity()));
		}
		if (items.isEmpty()) {
			throw ApiException.badRequest("ORDER_WITHOUT_ITEMS", "A encomenda não tem itens.");
		}
		itemRepository.saveAll(items);
		if (order.getStatus() == OrderStatus.RASCUNHO) {
			order.changeStatus(OrderStatus.CONFIRMADA, now);
			orderRepository.save(order);
		}
		Map<String, Object> payload = new LinkedHashMap<>();
		payload.put("deliveryId", delivery.getId());
		payload.put("orderId", order.getId());
		payload.put("courierId", safeUuid(request.courierId()));
		record(actor, deviceId, "DELIVERY_CREATED", delivery.getId(), payload);
		DeliveryResponse response = toResponse(delivery);
		changeRecorder.record("DELIVERY", delivery.getId(), "CREATED", response, actorId(actor), deviceId);
		return response;
	}

	/** Dias de histórico a que um entregador tem acesso. */
	static final int COURIER_HISTORY_DAYS = 15;

	@Transactional(readOnly = true)
	public PageResponse<DeliveryResponse> list(DeliveryStatus status, UUID courierId, UUID clientId, UUID orderId,
			Instant dateFrom, Instant dateTo, Pageable pageable, AuthenticatedUser actor) {
		boolean courierRestriction = actor != null && actor.hasRole("COURIER")
				&& !actor.hasAnyRole("ADMIN", "MANAGER", "FINANCE", "WAREHOUSE");
		if (courierRestriction) {
			courierId = actor.id();
		}
		Specification<Delivery> spec = (root, query, cb) -> cb.conjunction();
		if (courierRestriction) {
			// O entregador vê sempre as entregas por fazer (de hoje ou
			// expiradas, por antigas que sejam); o resto só dos últimos 15 dias.
			Instant limit = Instant.now().minus(java.time.Duration.ofDays(COURIER_HISTORY_DAYS));
			spec = spec.and((root, query, cb) -> cb.or(
					root.get("status").in(DeliveryStatus.PENDENTE, DeliveryStatus.EM_ROTA, DeliveryStatus.REMARCADA),
					cb.greaterThanOrEqualTo(root.get("updatedAt"), limit)));
		}
		if (status != null) {
			spec = spec.and((root, query, cb) -> cb.equal(root.get("status"), status));
		}
		if (courierId != null) {
			UUID courier = courierId;
			spec = spec.and((root, query, cb) -> cb.equal(root.get("courierId"), courier));
		}
		if (orderId != null) {
			UUID order = orderId;
			spec = spec.and((root, query, cb) -> cb.equal(root.get("orderId"), order));
		}
		if (clientId != null) {
			List<UUID> orderIds = orderRepository.findIdsByClientId(clientId);
			if (orderIds.isEmpty()) {
				return PageResponse.from(Page.<DeliveryResponse>empty(pageable));
			}
			spec = spec.and((root, query, cb) -> root.get("orderId").in(orderIds));
		}
		if (dateFrom != null) {
			Instant from = dateFrom;
			spec = spec.and((root, query, cb) -> cb.greaterThanOrEqualTo(root.get("createdAt"), from));
		}
		if (dateTo != null) {
			spec = spec.and((root, query, cb) -> cb.lessThan(root.get("createdAt"), dateTo));
		}
		Page<DeliveryResponse> page = deliveryRepository.findAll(spec, pageable).map(this::toResponse);
		return PageResponse.from(page);
	}

	@Transactional(readOnly = true)
	public DeliveryResponse get(UUID id, AuthenticatedUser actor) {
		Delivery delivery = findDelivery(id);
		ensureVisible(delivery, actor);
		return toResponse(delivery);
	}

	@Transactional
	public DeliveryResponse assignCourier(UUID id, AssignCourierRequest request, AuthenticatedUser actor, String deviceId) {
		Delivery delivery = findDelivery(id);
		ensureAssignable(delivery);
		validateCourier(request.courierId());
		delivery.assignCourier(request.courierId(), Instant.now());
		deliveryRepository.save(delivery);
		record(actor, deviceId, "DELIVERY_ASSIGNED", delivery.getId(), Map.of("deliveryId", delivery.getId(), "courierId", request.courierId()));
		DeliveryResponse response = toResponse(delivery);
		changeRecorder.record("DELIVERY", delivery.getId(), "UPDATED", response, actorId(actor), deviceId);
		return response;
	}

	@Transactional
	public DeliveryResponse start(UUID id, AuthenticatedUser actor, String deviceId) {
		Delivery delivery = findDelivery(id);
		ensureCourierOwnership(delivery, actor);
		if (delivery.getStatus() != DeliveryStatus.PENDENTE && delivery.getStatus() != DeliveryStatus.REMARCADA) {
			throw ApiException.badRequest("INVALID_DELIVERY_STATUS", "A entrega não pode ser iniciada neste estado.");
		}
		Instant now = Instant.now();
		delivery.start(now);
		deliveryRepository.save(delivery);
		Order order = findOrder(delivery.getOrderId());
		if (order.getStatus() == OrderStatus.CONFIRMADA || order.getStatus() == OrderStatus.EM_PREPARACAO) {
			order.changeStatus(OrderStatus.EM_ROTA, now);
			orderRepository.save(order);
			recordOrderChange(order, actor, deviceId);
		}
		record(actor, deviceId, "DELIVERY_STARTED", delivery.getId(), Map.of("deliveryId", delivery.getId(), "orderId", delivery.getOrderId()));
		DeliveryResponse response = toResponse(delivery);
		changeRecorder.record("DELIVERY", delivery.getId(), "UPDATED", response, actorId(actor), deviceId);
		return response;
	}

	@Transactional
	public DeliveryResponse complete(UUID id, DeliveryCompleteRequest request, AuthenticatedUser actor, String deviceId) {
		Delivery delivery = findDelivery(id);
		ensureCourierOwnership(delivery, actor);
		if (delivery.getStatus() != DeliveryStatus.EM_ROTA && delivery.getStatus() != DeliveryStatus.PENDENTE) {
			throw ApiException.badRequest("INVALID_DELIVERY_STATUS", "A entrega não pode ser concluída neste estado.");
		}
		Order order = findOrder(delivery.getOrderId());
		Instant now = Instant.now();
		List<DeliveryItem> items = itemRepository.findByDelivery_Id(delivery.getId());
		applyDeliveredQuantities(items, request == null ? null : request.items());
		Client client = clientRepository.findById(order.getClientId()).orElseThrow();
		boolean partial = false;
		for (DeliveryItem item : items) {
			itemRepository.save(item);
			if (item.getQuantityDelivered() < item.getQuantityOrdered()) {
				partial = true;
			}
			if (item.getQuantityDelivered() > item.getQuantityOrdered()) {
				throw ApiException.badRequest("INVALID_DELIVERED_QUANTITY", "Quantidade entregue excede a encomendada.");
			}
		}
		if ("ANONIMO".equals(client.getCustomerType())) {
			int deliveredCount = items.stream().mapToInt(DeliveryItem::getQuantityDelivered).sum();
			int collectedCount = request == null || request.collectedEmptyBottleIds() == null
					? 0 : request.collectedEmptyBottleIds().size();
			if (collectedCount != deliveredCount) {
				throw ApiException.badRequest("EMPTY_BOTTLE_COUNT_MISMATCH",
						"O cliente anônimo devolve um galão vazio por cada cheio entregue.");
			}
		}
		UUID correlationId = UUID.randomUUID();
		// movimentos de garrafões (atómico na mesma transação)
		if (request != null && request.deliveredBottleIds() != null && !request.deliveredBottleIds().isEmpty()) {
			bottleService.move(new BottleMoveRequest(request.deliveredBottleIds(), BottleMovementType.DELIVER_TO_CLIENT,
					BottleState.CHEIO, HolderType.CLIENTE, order.getClientId(), correlationId,
					"Entrega " + delivery.getCode(), request.notes()), actor, deviceId);
		}
		if (request != null && request.collectedEmptyBottleIds() != null && !request.collectedEmptyBottleIds().isEmpty()) {
			// Os vazios recolhidos voltam direto ao armazém (o entregador nunca
			// fica com garrafões).
			bottleService.move(new BottleMoveRequest(request.collectedEmptyBottleIds(), BottleMovementType.COLLECT_EMPTY,
					BottleState.VAZIO, HolderType.ARMAZEM, null, correlationId,
					"Recolha na entrega " + delivery.getCode(), request.notes()), actor, deviceId);
		}

		DeliveryStatus finalStatus = partial ? DeliveryStatus.PARCIAL : DeliveryStatus.CONCLUIDA;
		// As observações do entregador ficam na entrega (a gestão vê-as).
		if (request != null) {
			delivery.addNotes(request.notes());
		}
		delivery.complete(finalStatus, now);
		deliveryRepository.save(delivery);
		order.changeStatus(OrderStatus.CONCLUIDA, now); // parcial fecha encomenda atual; remanescente deve gerar nova encomenda (manual por agora)
		orderRepository.save(order);
		recordOrderChange(order, actor, deviceId);

		if (request != null && request.paymentAmount() != null && request.paymentAmount().compareTo(BigDecimal.ZERO) > 0) {
			registerDeliveryPayment(request, order, delivery, actor, deviceId, now);
		}

		Map<String, Object> payload = new LinkedHashMap<>();
		payload.put("deliveryId", delivery.getId());
		payload.put("orderId", order.getId());
		payload.put("status", finalStatus);
		payload.put("deliveredBottleIds", request == null || request.deliveredBottleIds() == null ? List.of() : request.deliveredBottleIds());
		payload.put("collectedEmptyBottleIds", request == null || request.collectedEmptyBottleIds() == null ? List.of() : request.collectedEmptyBottleIds());
		payload.put("correlationId", correlationId.toString());
		record(actor, deviceId, partial ? "DELIVERY_PARTIALLY_COMPLETED" : "DELIVERY_COMPLETED", delivery.getId(), payload);
		DeliveryResponse response = toResponse(delivery);
		changeRecorder.record("DELIVERY", delivery.getId(), "UPDATED", response, actorId(actor), deviceId);
		return response;
	}

	@Transactional
	public DeliveryResponse fail(UUID id, DeliveryFailRequest request, AuthenticatedUser actor, String deviceId) {
		Delivery delivery = findDelivery(id);
		ensureCourierOwnership(delivery, actor);
		if (delivery.getStatus() == DeliveryStatus.CONCLUIDA || delivery.getStatus() == DeliveryStatus.CANCELADA) {
			throw ApiException.badRequest("INVALID_DELIVERY_STATUS", "A entrega já foi concluída/cancelada.");
		}
		Instant now = Instant.now();
		if (request.rescheduleFor() != null) {
			delivery.reschedule(request.rescheduleFor(), request.reason(), now);
			occurrenceRepository.save(new DeliveryOccurrence(UUID.randomUUID(), delivery.getId(), DeliveryOccurrenceType.REMARCACAO, request.reason(), actorId(actor), now));
			record(actor, deviceId, "DELIVERY_RESCHEDULED", delivery.getId(), Map.of("deliveryId", delivery.getId(), "reason", request.reason(), "rescheduledFor", request.rescheduleFor().toString()));
		} else {
			delivery.fail(request.reason(), now);
			occurrenceRepository.save(new DeliveryOccurrence(UUID.randomUUID(), delivery.getId(), DeliveryOccurrenceType.FALHA, request.reason(), actorId(actor), now));
			record(actor, deviceId, "DELIVERY_FAILED", delivery.getId(), Map.of("deliveryId", delivery.getId(), "reason", request.reason()));
		}
		deliveryRepository.save(delivery);
		DeliveryResponse response = toResponse(delivery);
		changeRecorder.record("DELIVERY", delivery.getId(), "UPDATED", response, actorId(actor), deviceId);
		return response;
	}

	@Transactional
	public DeliveryResponse reschedule(UUID id, DeliveryRescheduleRequest request, AuthenticatedUser actor, String deviceId) {
		Delivery delivery = findDelivery(id);
		ensureCourierOwnership(delivery, actor);
		if (delivery.getStatus() == DeliveryStatus.CONCLUIDA || delivery.getStatus() == DeliveryStatus.CANCELADA) {
			throw ApiException.badRequest("INVALID_DELIVERY_STATUS", "A entrega já foi concluída/cancelada.");
		}
		Instant now = Instant.now();
		delivery.reschedule(request.scheduledFor(), request.reason(), now);
		deliveryRepository.save(delivery);
		occurrenceRepository.save(new DeliveryOccurrence(UUID.randomUUID(), delivery.getId(),
				DeliveryOccurrenceType.REMARCACAO, request.reason(), actorId(actor), now));
		record(actor, deviceId, "DELIVERY_RESCHEDULED", delivery.getId(),
				Map.of("deliveryId", delivery.getId(), "reason", request.reason(),
						"rescheduledFor", request.scheduledFor().toString()));
		DeliveryResponse response = toResponse(delivery);
		changeRecorder.record("DELIVERY", delivery.getId(), "UPDATED", response, actorId(actor), deviceId);
		return response;
	}

	@Transactional
	public DeliveryOccurrenceResponse addOccurrence(UUID id, DeliveryOccurrenceRequest request,
			AuthenticatedUser actor, String deviceId) {
		Delivery delivery = findDelivery(id);
		ensureCourierOwnership(delivery, actor);
		Instant now = Instant.now();
		DeliveryOccurrence occurrence = occurrenceRepository.save(new DeliveryOccurrence(UUID.randomUUID(),
				delivery.getId(), request.type(), request.description().trim(), actorId(actor), now));
		record(actor, deviceId, "DELIVERY_OCCURRENCE_RECORDED", delivery.getId(),
				Map.of("deliveryId", delivery.getId(), "type", request.type().name(),
						"description", request.description().trim()));
		changeRecorder.record("DELIVERY", delivery.getId(), "UPDATED", toResponse(delivery),
				actorId(actor), deviceId);
		return DeliveryOccurrenceResponse.from(occurrence);
	}

	@Transactional
	public DeliveryResponse cancel(UUID id, String reason, AuthenticatedUser actor, String deviceId) {
		Delivery delivery = findDelivery(id);
		if (delivery.getStatus() == DeliveryStatus.CONCLUIDA) {
			throw ApiException.badRequest("INVALID_DELIVERY_STATUS", "Não é possível cancelar uma entrega concluída.");
		}
		if (!StringUtils.hasText(reason)) {
			throw ApiException.badRequest("REASON_REQUIRED", "Indique o motivo do cancelamento.");
		}
		Instant now = Instant.now();
		delivery.cancel(reason, now);
		deliveryRepository.save(delivery);
		Order order = findOrder(delivery.getOrderId());
		order.changeStatus(OrderStatus.CANCELADA, now);
		orderRepository.save(order);
		occurrenceRepository.save(new DeliveryOccurrence(UUID.randomUUID(), delivery.getId(), DeliveryOccurrenceType.CANCELAMENTO, reason, actorId(actor), now));
		record(actor, deviceId, "DELIVERY_CANCELLED", delivery.getId(), Map.of("deliveryId", delivery.getId(), "reason", reason));
		DeliveryResponse response = toResponse(delivery);
		changeRecorder.record("DELIVERY", delivery.getId(), "UPDATED", response, actorId(actor), deviceId);
		changeRecorder.record("ORDER", order.getId(), "UPDATED",
				com.jolaju.backend.order.dto.OrderResponse.from(order,
						orderItemRepository.findByOrder_Id(order.getId()).stream()
								.map(com.jolaju.backend.order.dto.OrderItemResponse::from).toList()),
				actorId(actor), deviceId);
		return response;
	}

	@Transactional(readOnly = true)
	public List<DeliveryResponse> todayForCourier(UUID courierId) {
		LocalDate today = LocalDate.now(ZoneOffset.UTC);
		Instant from = today.atStartOfDay().toInstant(ZoneOffset.UTC);
		Instant to = today.plusDays(1).atStartOfDay().toInstant(ZoneOffset.UTC);
		return deliveryRepository.findByCourierIdAndScheduledForBetweenOrderByScheduledForAsc(courierId, from, to)
				.stream().map(this::toResponse).toList();
	}

	private void registerDeliveryPayment(DeliveryCompleteRequest request, Order order, Delivery delivery, AuthenticatedUser actor, String deviceId, Instant now) {
		FinanceCategory category = financeCategoryRepository.findAll().stream()
				.filter(c -> c.getType() == MovementType.ENTRADA && c.isActive())
				.findFirst()
				.orElseGet(() -> {
					FinanceCategory created = financeCategoryRepository.save(new FinanceCategory(UUID.randomUUID(), "Venda de água", MovementType.ENTRADA, true, now));
					changeRecorder.record("FINANCE_CATEGORY", created.getId(), "CREATED",
							com.jolaju.backend.finance.dto.FinanceCategoryResponse.from(created), actorId(actor), deviceId);
					return created;
				});
		PaymentMethod method = parsePaymentMethod(request.paymentMethod());
		FinanceMovement movement = new FinanceMovement(UUID.randomUUID(), MovementType.ENTRADA, request.paymentAmount(), now,
				category.getId(), "Pagamento entrega " + delivery.getCode(), method, trim(request.paymentReference()),
				actorId(actor), order.getClientId(), order.getId(), delivery.getId(), null, null, deviceId, false, now);
		financeMovementRepository.save(movement);
		record(actor, deviceId, "PAYMENT_RECEIVED", delivery.getId(), Map.of("deliveryId", delivery.getId(), "orderId", order.getId(), "amount", request.paymentAmount().toPlainString(), "method", method.name()));
		changeRecorder.record("FINANCIAL_MOVEMENT", movement.getId(), "CREATED",
				FinanceMovementResponse.from(movement), actorId(actor), deviceId);
	}

	private void recordOrderChange(Order order, AuthenticatedUser actor, String deviceId) {
		changeRecorder.record("ORDER", order.getId(), "UPDATED",
				com.jolaju.backend.order.dto.OrderResponse.from(order,
						orderItemRepository.findByOrder_Id(order.getId()).stream()
								.map(com.jolaju.backend.order.dto.OrderItemResponse::from).toList()),
				actorId(actor), deviceId);
	}

	private void applyDeliveredQuantities(List<DeliveryItem> items, List<DeliveredItemRequest> requests) {
		if (requests == null || requests.isEmpty()) {
			for (DeliveryItem item : items) {
				item.deliver(item.getQuantityOrdered());
			}
			return;
		}
		Map<UUID, Integer> map = new LinkedHashMap<>();
		for (DeliveredItemRequest req : requests) {
			map.put(req.deliveryItemId(), req.quantityDelivered());
		}
		for (DeliveryItem item : items) {
			Integer qty = map.get(item.getId());
			item.deliver(qty == null ? item.getQuantityOrdered() : qty);
		}
	}

	private Delivery findDelivery(UUID id) {
		return deliveryRepository.findById(id).orElseThrow(() -> ApiException.notFound("DELIVERY_NOT_FOUND", "Entrega não encontrada."));
	}
	private Order findOrder(UUID id) {
		return orderRepository.findById(id).orElseThrow(() -> ApiException.notFound("ORDER_NOT_FOUND", "Encomenda não encontrada."));
	}
	private void ensureVisible(Delivery delivery, AuthenticatedUser actor) {
		if (actor == null || actor.hasAnyRole("ADMIN", "MANAGER", "FINANCE", "WAREHOUSE")) {
			return;
		}
		if (actor.hasRole("COURIER") && actor.id().equals(delivery.getCourierId())) {
			return;
		}
		throw ApiException.forbidden("DELIVERY_ACCESS_DENIED", "Não tem acesso a esta entrega.");
	}

	private void ensureCourierOwnership(Delivery delivery, AuthenticatedUser actor) {
		if (actor != null && actor.hasRole("COURIER") && !actor.hasAnyRole("ADMIN", "MANAGER")
				&& !actor.id().equals(delivery.getCourierId())) {
			throw ApiException.forbidden("DELIVERY_ACCESS_DENIED", "A entrega está atribuída a outro entregador.");
		}
	}

	private void validateCourier(UUID courierId) {
		if (courierId == null) {
			return;
		}
		User courier = userRepository.findById(courierId)
				.orElseThrow(() -> ApiException.notFound("COURIER_NOT_FOUND", "Entregador não encontrado."));
		if (!courier.isActive() || !courier.roleCodes().contains("COURIER")) {
			throw ApiException.badRequest("INVALID_COURIER", "O utilizador indicado não é um entregador ativo.");
		}
	}

	private void ensureAssignable(Delivery delivery) {
		if (delivery.getStatus() == DeliveryStatus.CONCLUIDA || delivery.getStatus() == DeliveryStatus.CANCELADA) {
			throw ApiException.badRequest("INVALID_DELIVERY_STATUS", "A entrega não pode ser atribuída neste estado.");
		}
	}
	private DeliveryResponse toResponse(Delivery delivery) {
		List<DeliveryItemResponse> items = itemRepository.findByDelivery_Id(delivery.getId()).stream().map(DeliveryItemResponse::from).toList();
		List<DeliveryOccurrenceResponse> occurrences = occurrenceRepository.findByDeliveryIdOrderByCreatedAtDesc(delivery.getId()).stream().map(DeliveryOccurrenceResponse::from).toList();
		return deliveryContext.enrich(DeliveryResponse.from(delivery, items, occurrences));
	}
	private void record(AuthenticatedUser actor, String deviceId, String type, UUID aggregateId, Map<String, Object> payload) {
		eventRecorder.record(type, "DELIVERY", aggregateId, actor, deviceId, payload);
	}
	private UUID actorId(AuthenticatedUser actor) { return actor == null ? null : actor.id(); }
	private String trim(String v) { return StringUtils.hasText(v) ? v.trim() : null; }
	private String safeUuid(UUID id) { return id == null ? null : id.toString(); }
	private PaymentMethod parsePaymentMethod(String value) {
		if (!StringUtils.hasText(value)) return PaymentMethod.DINHEIRO;
		try { return PaymentMethod.valueOf(value.trim().toUpperCase()); } catch (Exception e) { return PaymentMethod.OUTRO; }
	}
}
