package com.jolaju.backend.sync;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.Instant;
import java.time.LocalDate;
import java.time.YearMonth;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import com.jolaju.backend.bottle.Bottle;
import com.jolaju.backend.bottle.BottleMovementType;
import com.jolaju.backend.bottle.BottleRepository;
import com.jolaju.backend.bottle.BottleService;
import com.jolaju.backend.bottle.BottleState;
import com.jolaju.backend.bottle.HolderType;
import com.jolaju.backend.bottle.dto.BottleMoveRequest;
import com.jolaju.backend.bottle.dto.BottleMoveResult;
import com.jolaju.backend.bottle.dto.BottleResponse;
import com.jolaju.backend.client.Client;
import com.jolaju.backend.client.ClientRepository;
import com.jolaju.backend.client.ClientSource;
import com.jolaju.backend.client.ClientStatus;
import com.jolaju.backend.client.ResidenceType;
import com.jolaju.backend.client.dto.ClientResponse;
import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.common.util.PhoneNormalizer;
import com.jolaju.backend.delivery.Delivery;
import com.jolaju.backend.delivery.DeliveryItem;
import com.jolaju.backend.delivery.DeliveryItemRepository;
import com.jolaju.backend.delivery.DeliveryOccurrence;
import com.jolaju.backend.delivery.DeliveryOccurrenceRepository;
import com.jolaju.backend.delivery.DeliveryOccurrenceType;
import com.jolaju.backend.delivery.DeliveryRepository;
import com.jolaju.backend.delivery.DeliveryStatus;
import com.jolaju.backend.delivery.dto.DeliveryItemResponse;
import com.jolaju.backend.delivery.dto.DeliveryOccurrenceResponse;
import com.jolaju.backend.delivery.dto.DeliveryResponse;
import com.jolaju.backend.event.EventRecorder;
import com.jolaju.backend.subscription.SubscriptionDtos.EndRequest;
import com.jolaju.backend.subscription.SubscriptionDtos.ExtraRequest;
import com.jolaju.backend.subscription.SubscriptionDtos.PlanRequest;
import com.jolaju.backend.subscription.SubscriptionDtos.PromotionRequest;
import com.jolaju.backend.subscription.SubscriptionDtos.SubscribeRequest;
import com.jolaju.backend.subscription.SubscriptionService;
import com.jolaju.backend.finance.FinanceCategory;
import com.jolaju.backend.finance.FinanceCategoryRepository;
import com.jolaju.backend.finance.FinanceMovement;
import com.jolaju.backend.finance.FinanceMovementRepository;
import com.jolaju.backend.finance.MovementType;
import com.jolaju.backend.finance.Payable;
import com.jolaju.backend.finance.PayableOccurrence;
import com.jolaju.backend.finance.PayableOccurrenceRepository;
import com.jolaju.backend.finance.PayableOccurrenceStatus;
import com.jolaju.backend.finance.PayableRecurrence;
import com.jolaju.backend.finance.PayableRepository;
import com.jolaju.backend.finance.PayableType;
import com.jolaju.backend.finance.PaymentMethod;
import com.jolaju.backend.finance.dto.FinanceCategoryResponse;
import com.jolaju.backend.finance.dto.FinanceMovementResponse;
import com.jolaju.backend.finance.dto.PayableOccurrenceResponse;
import com.jolaju.backend.finance.dto.PayableResponse;
import com.jolaju.backend.order.Order;
import com.jolaju.backend.order.OrderItem;
import com.jolaju.backend.order.OrderItemRepository;
import com.jolaju.backend.order.OrderRepository;
import com.jolaju.backend.order.OrderSource;
import com.jolaju.backend.order.OrderStatus;
import com.jolaju.backend.order.dto.OrderItemResponse;
import com.jolaju.backend.order.dto.OrderResponse;
import com.jolaju.backend.security.AuthenticatedUser;
import com.jolaju.backend.sequence.CodeSequenceService;
import com.jolaju.backend.user.User;
import com.jolaju.backend.user.UserRepository;
import com.jolaju.backend.sync.dto.SyncEventEnvelope;
import com.jolaju.backend.sync.dto.SyncEventResultView;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

/**
 * Aplica um evento offline ao modelo autoritativo.
 *
 * Cada evento corre na sua própria transação ({@code REQUIRES_NEW}) para que
 * uma rejeição não deixe alterações parciais nem impeça os restantes eventos
 * independentes do lote. A idempotência é garantida por {@code sync_event_results}.
 */
@Service
public class SyncEventProcessor {

	private final SyncEventResultRepository resultRepository;
	private final SyncChangeRepository changeRepository;
	private final SyncChangeRecorder changeRecorder;
	private final EventRecorder eventRecorder;
	private final CodeSequenceService codeSequenceService;
	private final ClientRepository clientRepository;
	private final OrderRepository orderRepository;
	private final OrderItemRepository orderItemRepository;
	private final DeliveryRepository deliveryRepository;
	private final DeliveryItemRepository deliveryItemRepository;
	private final DeliveryOccurrenceRepository deliveryOccurrenceRepository;
	private final FinanceCategoryRepository financeCategoryRepository;
	private final FinanceMovementRepository financeMovementRepository;
	private final PayableRepository payableRepository;
	private final PayableOccurrenceRepository payableOccurrenceRepository;
	private final BottleRepository bottleRepository;
	private final BottleService bottleService;
	private final UserRepository userRepository;
	private final com.jolaju.backend.delivery.DeliveryContext deliveryContext;
	private final com.jolaju.backend.delivery.DeliveryService deliveryService;
	private final SubscriptionService subscriptionService;
	private final com.jolaju.backend.user.UserAdminService userAdminService;
	private final com.jolaju.backend.product.ProductService productService;
	private final com.jolaju.backend.finance.FinanceService financeService;
	private final com.jolaju.backend.sms.SmsService smsService;

	public SyncEventProcessor(SyncEventResultRepository resultRepository, SyncChangeRepository changeRepository,
			SyncChangeRecorder changeRecorder, EventRecorder eventRecorder, CodeSequenceService codeSequenceService,
			ClientRepository clientRepository, OrderRepository orderRepository, OrderItemRepository orderItemRepository,
			DeliveryRepository deliveryRepository, DeliveryItemRepository deliveryItemRepository,
			DeliveryOccurrenceRepository deliveryOccurrenceRepository,
			FinanceCategoryRepository financeCategoryRepository,
			FinanceMovementRepository financeMovementRepository, PayableRepository payableRepository,
			PayableOccurrenceRepository payableOccurrenceRepository, BottleRepository bottleRepository,
			BottleService bottleService, UserRepository userRepository,
			com.jolaju.backend.delivery.DeliveryContext deliveryContext,
			com.jolaju.backend.delivery.DeliveryService deliveryService, SubscriptionService subscriptionService,
			com.jolaju.backend.user.UserAdminService userAdminService,
			com.jolaju.backend.product.ProductService productService,
			com.jolaju.backend.finance.FinanceService financeService,
			com.jolaju.backend.sms.SmsService smsService) {
		this.smsService = smsService;
		this.userAdminService = userAdminService;
		this.productService = productService;
		this.financeService = financeService;
		this.deliveryContext = deliveryContext;
		this.deliveryService = deliveryService;
		this.subscriptionService = subscriptionService;
		this.resultRepository = resultRepository;
		this.changeRepository = changeRepository;
		this.changeRecorder = changeRecorder;
		this.eventRecorder = eventRecorder;
		this.codeSequenceService = codeSequenceService;
		this.clientRepository = clientRepository;
		this.orderRepository = orderRepository;
		this.orderItemRepository = orderItemRepository;
		this.deliveryRepository = deliveryRepository;
		this.deliveryItemRepository = deliveryItemRepository;
		this.deliveryOccurrenceRepository = deliveryOccurrenceRepository;
		this.financeCategoryRepository = financeCategoryRepository;
		this.financeMovementRepository = financeMovementRepository;
		this.payableRepository = payableRepository;
		this.payableOccurrenceRepository = payableOccurrenceRepository;
		this.bottleRepository = bottleRepository;
		this.bottleService = bottleService;
		this.userRepository = userRepository;
	}

	@Transactional(propagation = Propagation.REQUIRES_NEW)
	public SyncEventResultView process(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event) {
		UUID eventId = event.eventId();
		String eventType = trim(event.eventType());
		if (eventId == null) {
			throw ApiException.badRequest("EVENT_ID_REQUIRED", "Cada evento tem de indicar event_id.");
		}
		if (!StringUtils.hasText(eventType)) {
			throw ApiException.badRequest("EVENT_TYPE_REQUIRED", "Cada evento tem de indicar event_type.");
		}
		int schemaVersion = event.schemaVersion() == null ? 1 : event.schemaVersion();
		if (schemaVersion != 1) {
			throw ApiException.badRequest("UNSUPPORTED_SCHEMA_VERSION",
					"Versão de schema não suportada: " + schemaVersion + ".");
		}
		UUID actorId = uuid(event.actorId());
		if (actorId == null) {
			actorId = actor == null ? null : actor.id();
		}
		String payloadHash = SyncPayloadHasher.hash(event.payload());

		SyncEventResult existing = resultRepository.findById(eventId).orElse(null);
		if (existing != null) {
			if (existing.getPayloadHash().equals(payloadHash)) {
				// Reenvio legítimo: devolve o resultado original. Um evento já
				// rejeitado continua rejeitado para não perder o erro original.
				String status = "REJECTED".equals(existing.getStatus()) ? "REJECTED" : "DUPLICATE";
				return new SyncEventResultView(eventId, status, existing.getServerSequence(),
						existing.getCode(), existing.getMessage(), existing.getAggregateVersion());
			}
			return new SyncEventResultView(eventId, "CONFLICT", null, "IDEMPOTENCY_PAYLOAD_MISMATCH",
					"O mesmo event_id foi reenviado com um payload diferente.", null);
		}

		Instant now = event.occurredAt() == null ? Instant.now() : event.occurredAt();
		String normalizedType = eventType.toUpperCase();
		UUID aggregateId = event.aggregateId();

		switch (normalizedType) {
			case "CLIENT_CREATED" -> applyClientCreated(deviceId, actor, actorId, event, aggregateId, now);
			case "CLIENT_STATUS_CHANGED" -> applyClientStatusChanged(deviceId, actor, event, now);
			case "CLIENT_UPDATED" -> applyClientUpdated(deviceId, actor, event, now);
			case "CLIENT_DELETED" -> applyClientDeleted(deviceId, actor, event, now);
			case "ORDER_CREATED" -> applyOrderCreated(deviceId, actor, actorId, event, aggregateId, now);
			case "ORDER_STATUS_CHANGED", "ORDER_CANCELLED" -> applyOrderStatusChanged(deviceId, actor, event, now);
			case "DELIVERY_CREATED" -> applyDeliveryCreated(deviceId, actor, actorId, event, aggregateId, now);
			case "DELIVERY_ASSIGNED" -> applyDeliveryAssigned(deviceId, actor, event, now);
			case "DELIVERY_STARTED" -> applyDeliveryStarted(deviceId, actor, event, now);
			case "DELIVERY_COMPLETED" -> applyDeliveryCompleted(deviceId, actor, event, now);
			case "DELIVERY_FAILED" -> applyDeliveryFailed(deviceId, actor, event, now);
			case "DELIVERY_RESCHEDULED" -> applyDeliveryRescheduled(deviceId, actor, event, now);
			case "FINANCE_MOVEMENT_RECORDED", "FINANCIAL_MOVEMENT_CREATED" ->
				applyFinanceMovement(deviceId, actor, actorId, event, aggregateId, now);
			case "PAYABLE_CREATED" -> applyPayableCreated(deviceId, actor, actorId, event, aggregateId, now);
			case "PAYABLE_PAID" -> applyPayablePaid(deviceId, actor, actorId, event, now);
			case "BOTTLE_MOVEMENT_RECORDED" -> applyBottleMovement(deviceId, actor, event, now);
			case "DELIVERY_CANCELLED" -> applyDeliveryCancelled(deviceId, actor, event);
			case "PLAN_SAVED" -> applyPlanSaved(actor, event);
			case "PROMOTION_SAVED" -> applyPromotionSaved(actor, event);
			case "SUBSCRIPTION_CREATED" -> applySubscriptionCreated(deviceId, actor, event);
			case "SUBSCRIPTION_ENDED" -> applySubscriptionEnded(deviceId, actor, event);
			case "SUBSCRIPTION_EXTRA" -> applySubscriptionExtra(deviceId, actor, event);
			case "COURIER_CREATED" -> applyCourierCreated(deviceId, actor, event);
			case "SMS_QUEUED" -> applySmsQueued(deviceId, actor, event);
			case "PRODUCT_SAVED" -> applyProductSaved(actor, event);
			case "FINANCE_CATEGORY_SAVED" -> applyCategorySaved(deviceId, actor, event);
			case "COURIER_UPDATED" -> applyCourierUpdated(deviceId, actor, event);
			case "COURIER_PASSWORD_RESET" -> applyCourierPassword(deviceId, actor, event);
			case "COURIER_DELETED" -> applyCourierDeleted(deviceId, actor, event);
			case "BOTTLE_UPDATED" -> applyBottleUpdated(deviceId, actor, event);
			case "BOTTLE_DELETED" -> applyBottleDeleted(deviceId, actor, event);
			case "ORDER_UPDATED" -> applyOrderUpdated(deviceId, actor, event, now);
			case "ORDER_DELETED" -> applyOrderDeleted(deviceId, actor, event, now);
			case "FINANCE_MOVEMENT_UPDATED" -> applyMovementUpdated(deviceId, actor, event, now);
			case "FINANCE_MOVEMENT_DELETED" -> applyMovementDeleted(deviceId, actor, event, now);
			case "FINANCE_CATEGORY_DELETED" -> applyCategoryDeleted(deviceId, actor, event, now);
			case "PAYABLE_UPDATED" -> applyPayableUpdated(deviceId, actor, event, now);
			case "PAYABLE_DELETED" -> applyPayableDeleted(deviceId, actor, event, now);
			case "PLAN_DELETED" -> applySimpleDelete(deviceId, actor, event, now, "plan_id", "PLAN",
					subscriptionService::deletePlan);
			case "PROMOTION_DELETED" -> applySimpleDelete(deviceId, actor, event, now, "promotion_id",
					"PROMOTION", subscriptionService::deletePromotion);
			case "PRODUCT_DELETED" -> applySimpleDelete(deviceId, actor, event, now, "product_id", "PRODUCT",
					productService::delete);
			case "SUBSCRIPTION_DELETED" -> applySimpleDelete(deviceId, actor, event, now, "subscription_id",
					"SUBSCRIPTION", id -> subscriptionService.delete(id, actor, deviceId));
			default -> throw ApiException.badRequest("UNKNOWN_EVENT_TYPE",
					"Tipo de evento não suportado: " + eventType + ".");
		}

		Long serverSequence = changeRepository.findTopByOrderByServerSequenceDesc()
				.map(SyncChange::getServerSequence).orElse(null);
		SyncEventResult result = new SyncEventResult(eventId, deviceId, actorId, normalizedType, schemaVersion,
				"ACCEPTED", serverSequence, null, null, null, payloadHash, Instant.now());
		resultRepository.save(result);
		return new SyncEventResultView(eventId, "ACCEPTED", serverSequence, null, null, null);
	}

	// ------------------------------------------------------------------ clientes

	private void applyClientCreated(String deviceId, AuthenticatedUser actor, UUID actorId,
			SyncEventEnvelope event, UUID aggregateId, Instant now) {
		Map<String, Object> payload = payload(event);
		UUID id = uuidOr(payload.get("client_id"), aggregateId);
		if (id == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "CLIENT_CREATED sem client_id.");
		}
		if (clientRepository.existsById(id)) {
			return;
		}
		String name = text(payload.get("name"));
		String rawPhone = textOr(payload.get("phone_raw"), text(payload.get("phone")));
		String block = textOr(payload.get("block"), "Sem quarteirão");
		String locationReference = textOr(payload.get("location_reference"), block);
		if (!StringUtils.hasText(name) || !StringUtils.hasText(rawPhone)) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "CLIENT_CREATED exige name e phone.");
		}
		String phone;
		try {
			phone = PhoneNormalizer.normalize(rawPhone);
		}
		catch (IllegalArgumentException exception) {
			throw ApiException.badRequest("INVALID_PHONE", exception.getMessage());
		}
		if (clientRepository.existsByPhoneAndDeletedAtIsNull(phone)) {
			throw ApiException.conflict("DUPLICATE_PHONE",
					"Já existe um cliente com este telefone no servidor.");
		}
		Client client = new Client(id, codeSequenceService.nextClientCode(), name, phone, rawPhone.trim(), block,
				residence(payload.get("residence_type")), text(payload.get("building")),
				text(payload.get("apartment")), locationReference, text(payload.get("notes")),
				clientStatus(payload.get("status"), ClientStatus.ATIVO),
				clientSource(payload.get("source")), uuid(payload.get("campaign_id")),
				actorId, true, bool(payload.get("consent_marketing")), text(payload.get("consent_version")), now);
		String customerType = text(payload.get("customer_type"));
		if ("SUBSCRITO".equalsIgnoreCase(customerType)) {
			client.setCustomerType("SUBSCRITO");
		} else if ("ANONIMO".equalsIgnoreCase(customerType)
				|| "INDEPENDENTE".equalsIgnoreCase(customerType)) {
			client.setCustomerType("ANONIMO");
		}
		clientRepository.save(client);
		recordEvent("CLIENT_CREATED", "CLIENT", id, actor, deviceId, payload);
		recordChange("CLIENT", id, "CREATED", ClientResponse.from(client), actor, deviceId);
	}

	private void applyClientStatusChanged(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		Map<String, Object> payload = payload(event);
		UUID id = uuidOr(payload.get("client_id"), event.aggregateId());
		if (id == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "CLIENT_STATUS_CHANGED sem client_id.");
		}
		Client client = clientRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("CLIENT_NOT_FOUND", "Cliente não encontrado."));
		ClientStatus target = clientStatus(payload.get("to"), null);
		if (target == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "Estado de cliente inválido.");
		}
		if (client.getStatus() == target) {
			return;
		}
		client.changeStatus(target, now);
		clientRepository.save(client);
		recordEvent("CLIENT_STATUS_CHANGED", "CLIENT", id, actor, deviceId,
				Map.of("clientId", id, "from", client.getStatus(), "to", target));
		recordChange("CLIENT", id, "UPDATED", ClientResponse.from(client), actor, deviceId);
	}

	private void applyClientUpdated(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		requireManager(actor);
		Map<String, Object> payload = payload(event);
		Client client = clientFor(payload, event, "CLIENT_UPDATED");
		if (client.isDeleted()) {
			return;
		}
		String name = textOr(payload.get("name"), client.getName());
		String rawPhone = textOr(payload.get("phone_raw"), textOr(payload.get("phone"), client.getPhoneRaw()));
		String phone;
		try {
			phone = PhoneNormalizer.normalize(rawPhone);
		}
		catch (IllegalArgumentException exception) {
			throw ApiException.badRequest("INVALID_PHONE", exception.getMessage());
		}
		if (clientRepository.existsByPhoneAndDeletedAtIsNullAndIdNot(phone, client.getId())) {
			throw ApiException.conflict("DUPLICATE_PHONE", "Já existe outro cliente com este telefone.");
		}
		String block = textOr(payload.get("block"), client.getBlock());
		String customerType = text(payload.get("customer_type"));
		if (customerType != null) {
			customerType = "SUBSCRITO".equalsIgnoreCase(customerType) ? "SUBSCRITO" : "ANONIMO";
		}
		client.update(name.trim(), phone, rawPhone.trim(), block,
				payload.containsKey("residence_type") ? residence(payload.get("residence_type"))
						: client.getResidenceType(),
				payload.containsKey("building") ? text(payload.get("building")) : client.getBuilding(),
				payload.containsKey("apartment") ? text(payload.get("apartment")) : client.getApartment(),
				textOr(payload.get("location_reference"), block),
				payload.containsKey("notes") ? text(payload.get("notes")) : client.getNotes(),
				customerType, now);
		clientRepository.save(client);
		recordEvent("CLIENT_UPDATED", "CLIENT", client.getId(), actor, deviceId, payload);
		recordChange("CLIENT", client.getId(), "UPDATED", ClientResponse.from(client), actor, deviceId);
	}

	/** O cliente sai das listas; encomendas, entregas e pagamentos ficam. */
	private void applyClientDeleted(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		requireManager(actor);
		Map<String, Object> payload = payload(event);
		Client client = clientFor(payload, event, "CLIENT_DELETED");
		if (client.isDeleted()) {
			return;
		}
		client.delete(now);
		clientRepository.save(client);
		subscriptionService.endActiveFor(client.getId(), actor, deviceId);
		subscriptionService.removeOpenWorkOf(client.getId(), actor);
		recordEvent("CLIENT_DELETED", "CLIENT", client.getId(), actor, deviceId,
				Map.of("clientId", client.getId(), "name", client.getName()));
		recordChange("CLIENT", client.getId(), "DELETED", ClientResponse.from(client), actor, deviceId);
	}

	private Client clientFor(Map<String, Object> payload, SyncEventEnvelope event, String type) {
		UUID id = uuidOr(payload.get("client_id"), event.aggregateId());
		if (id == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", type + " sem client_id.");
		}
		return clientRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("CLIENT_NOT_FOUND", "Cliente não encontrado."));
	}

	// ------------------------------------------------------------------ encomendas

	private void applyOrderCreated(String deviceId, AuthenticatedUser actor, UUID actorId,
			SyncEventEnvelope event, UUID aggregateId, Instant now) {
		Map<String, Object> payload = payload(event);
		UUID orderId = uuidOr(payload.get("order_id"), aggregateId);
		UUID clientId = uuid(payload.get("client_id"));
		if (orderId == null || clientId == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "ORDER_CREATED exige order_id e client_id.");
		}
		if (orderRepository.existsById(orderId)) {
			return;
		}
		Client client = clientRepository.findById(clientId)
				.orElseThrow(() -> ApiException.notFound("CLIENT_NOT_FOUND",
						"A encomenda referencia um cliente que ainda não existe no servidor."));
		int quantity = Math.max(1, integer(payload.get("bottles_full"), 1));
		int emptyBottles = integer(payload.get("bottles_empty"), 0);
		BigDecimal total = decimal(payload.get("total_amount"), BigDecimal.ZERO);
		boolean paymentRequired = bool(payload.get("payment_required"));
		Map<String, Object> payment = map(payload.get("payment"));
		if (paymentRequired && !"ANONIMO".equals(client.getCustomerType())) {
			throw ApiException.badRequest("INVALID_ANONYMOUS_ORDER",
					"Pagamento no pedido só é válido para clientes anônimos.");
		}
		if (paymentRequired && emptyBottles != quantity) {
			throw ApiException.badRequest("EMPTY_BOTTLE_COUNT_MISMATCH",
					"O cliente anônimo devolve um galão vazio por cada cheio.");
		}
		if (paymentRequired) {
			BigDecimal paymentAmount = decimal(payment.get("amount"), null);
			if (paymentAmount == null || paymentAmount.compareTo(BigDecimal.ZERO) <= 0
					|| paymentAmount.compareTo(total) != 0
					|| !StringUtils.hasText(text(payment.get("payment_method")))
					|| !StringUtils.hasText(text(payment.get("movement_id")))) {
				throw ApiException.badRequest("INVALID_ORDER_PAYMENT",
						"Indique o pagamento total e o método escolhido no pedido.");
			}
			if (paymentMethod(payment.get("payment_method")) == PaymentMethod.OUTRO) {
				throw ApiException.badRequest("INVALID_ORDER_PAYMENT_METHOD",
						"Use Cash, TPA ou transferência para pagar a encomenda.");
			}
		}
		String description = textOr(payload.get("description"), "Encomenda offline");
		BigDecimal unitPrice = total.divide(BigDecimal.valueOf(quantity), 2, RoundingMode.HALF_UP);
		String address = textOr(payload.get("address_snapshot"),
				client.getLocationReference() == null ? client.getBlock() : client.getLocationReference());
		Order order = new Order(orderId, codeSequenceService.nextOrderCode(), clientId,
				OrderStatus.CONFIRMADA, address, null, text(payload.get("notes")), total,
				OrderSource.SISTEMA, actorId, now);
		orderRepository.save(order);
		OrderItem orderItem = new OrderItem(UUID.randomUUID(), order, null, description, quantity,
				unitPrice, unitPrice.multiply(BigDecimal.valueOf(quantity)));
		orderItemRepository.save(orderItem);
		recordEvent("ORDER_CREATED", "ORDER", orderId, actor, deviceId, payload);
		recordChange("ORDER", orderId, "CREATED",
				OrderResponse.from(order, List.of(OrderItemResponse.from(orderItem))), actor, deviceId);

		Map<String, Object> deliveryPayload = map(payload.get("delivery"));
		UUID deliveryId = uuidOr(deliveryPayload.get("delivery_id"), uuid(payload.get("delivery_id")));
		if (deliveryId != null && !deliveryRepository.existsById(deliveryId)) {
			Instant scheduled = instant(deliveryPayload.get("scheduled_at"), now);
			Delivery delivery = new Delivery(deliveryId, codeSequenceService.nextDeliveryCode(), orderId,
					courierFor(deliveryPayload.get("courier_id"), actor), DeliveryStatus.PENDENTE, scheduled, null, now);
			deliveryRepository.save(delivery);
			DeliveryItem item = new DeliveryItem(UUID.randomUUID(), delivery, orderItem.getId(), null,
					description, quantity);
			deliveryItemRepository.save(item);
			recordChange("DELIVERY", deliveryId, "CREATED",
					deliveryContext.enrich(DeliveryResponse.from(delivery, List.of(DeliveryItemResponse.from(item)), List.of())),
					actor, deviceId);
		}
		if (paymentRequired) {
			UUID movementId = uuid(payment.get("movement_id"));
			Instant paidAt = instant(payment.get("occurred_at"), now);
			FinanceCategory paymentCategory = category(
					textOr(payment.get("category"), "Venda de água"),
					MovementType.ENTRADA, now, actor, deviceId);
			FinanceMovement movement = new FinanceMovement(movementId, MovementType.ENTRADA,
					decimal(payment.get("amount"), total), paidAt, paymentCategory.getId(),
					textOr(payment.get("description"), "Pagamento da encomenda " + order.getCode()),
					paymentMethod(payment.get("payment_method")), null, actorId, clientId, orderId,
					deliveryId, null, null, deviceId, true, now);
			financeMovementRepository.save(movement);
			recordEvent("FINANCE_MOVEMENT_CREATED", "FINANCIAL_MOVEMENT", movementId, actor, deviceId,
					Map.of("movement_id", movementId, "movement_type", "ENTRADA",
							"amount", movement.getAmount(), "order_id", orderId));
			recordChange("FINANCIAL_MOVEMENT", movementId, "CREATED",
					FinanceMovementResponse.from(movement), actor, deviceId);
		}
	}

	private void applyOrderStatusChanged(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		Map<String, Object> payload = payload(event);
		UUID id = uuidOr(payload.get("order_id"), event.aggregateId());
		if (id == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "Evento de encomenda sem order_id.");
		}
		Order order = orderRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("ORDER_NOT_FOUND", "Encomenda não encontrada."));
		OrderStatus target = orderStatus(payload.get("to"));
		if (target == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "Estado de encomenda inválido.");
		}
		if (order.getStatus() == target) {
			return;
		}
		order.changeStatus(target, now);
		orderRepository.save(order);
		recordEvent(target == OrderStatus.CANCELADA ? "ORDER_CANCELLED" : "ORDER_STATUS_CHANGED",
				"ORDER", id, actor, deviceId, payload);
		recordChange("ORDER", id, "UPDATED",
				OrderResponse.from(order, orderItemRepository.findByOrder_Id(id).stream()
						.map(OrderItemResponse::from).toList()), actor, deviceId);
	}

	// ------------------------------------------------------------------ entregas

	private void applyDeliveryCreated(String deviceId, AuthenticatedUser actor, UUID actorId,
			SyncEventEnvelope event, UUID aggregateId, Instant now) {
		Map<String, Object> payload = payload(event);
		UUID deliveryId = uuidOr(payload.get("delivery_id"), aggregateId);
		UUID orderId = uuid(payload.get("order_id"));
		if (deliveryId == null || orderId == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "DELIVERY_CREATED exige delivery_id e order_id.");
		}
		if (deliveryRepository.existsById(deliveryId)) {
			return;
		}
		Order order = orderRepository.findById(orderId)
				.orElseThrow(() -> ApiException.notFound("ORDER_NOT_FOUND", "Encomenda da entrega não encontrada."));
		Delivery delivery = new Delivery(deliveryId, codeSequenceService.nextDeliveryCode(), orderId,
				courierFor(payload.get("courier_id"), actor), DeliveryStatus.PENDENTE, instant(payload.get("scheduled_at"), now),
				text(payload.get("notes")), now);
		deliveryRepository.save(delivery);
		List<DeliveryItem> items = new ArrayList<>();
		for (OrderItem orderItem : orderItemRepository.findByOrder_Id(order.getId())) {
			items.add(new DeliveryItem(UUID.randomUUID(), delivery, orderItem.getId(), orderItem.getProductId(),
					orderItem.getDescription(), orderItem.getQuantity()));
		}
		if (items.isEmpty()) {
			DeliveryItem item = new DeliveryItem(UUID.randomUUID(), delivery, null, null,
					"Entrega offline", 1);
			items.add(item);
		}
		deliveryItemRepository.saveAll(items);
		recordEvent("DELIVERY_CREATED", "DELIVERY", deliveryId, actor, deviceId, payload);
		recordChange("DELIVERY", deliveryId, "CREATED", deliveryResponse(delivery), actor, deviceId);
	}

	private void applyDeliveryAssigned(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		if (actor == null || !actor.hasAnyRole("ADMIN", "MANAGER")) {
			throw ApiException.forbidden("FORBIDDEN", "Só a gestão pode atribuir entregadores.");
		}
		Delivery delivery = deliveryFor(event);
		if (delivery.getStatus() == DeliveryStatus.CONCLUIDA || delivery.getStatus() == DeliveryStatus.CANCELADA) {
			throw ApiException.badRequest("INVALID_DELIVERY_STATUS", "A entrega já está fechada.");
		}
		Map<String, Object> payload = payload(event);
		UUID courierId = uuid(payload.get("courier_id"));
		if (courierId == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "DELIVERY_ASSIGNED exige courier_id.");
		}
		requireCourier(courierId);
		delivery.assignCourier(courierId, now);
		deliveryRepository.save(delivery);
		recordEvent("DELIVERY_ASSIGNED", "DELIVERY", delivery.getId(), actor, deviceId, payload);
		recordChange("DELIVERY", delivery.getId(), "UPDATED", deliveryResponse(delivery), actor, deviceId);
	}

	/** Entregador indicado no evento (validado) ou o próprio ator, se for entregador. */
	private UUID courierFor(Object requested, AuthenticatedUser actor) {
		UUID courierId = uuid(requested);
		if (courierId == null) {
			return courierId(actor);
		}
		requireCourier(courierId);
		return courierId;
	}

	private void requireCourier(UUID courierId) {
		User courier = userRepository.findById(courierId)
				.orElseThrow(() -> ApiException.notFound("COURIER_NOT_FOUND", "Entregador não encontrado."));
		if (!courier.isActive() || !courier.roleCodes().contains("COURIER")) {
			throw ApiException.badRequest("INVALID_COURIER", "O utilizador indicado não é um entregador ativo.");
		}
	}

	private void applyDeliveryStarted(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		Delivery delivery = deliveryFor(event);
		if (delivery.getStatus() == DeliveryStatus.EM_ROTA) {
			return;
		}
		if (delivery.getStatus() != DeliveryStatus.PENDENTE && delivery.getStatus() != DeliveryStatus.REMARCADA) {
			throw ApiException.badRequest("INVALID_DELIVERY_STATUS",
					"A entrega não pode ser iniciada no estado atual.");
		}
		delivery.start(now);
		deliveryRepository.save(delivery);
		orderRepository.findById(delivery.getOrderId()).ifPresent(order -> {
			if (order.getStatus() == OrderStatus.CONFIRMADA || order.getStatus() == OrderStatus.EM_PREPARACAO) {
				order.changeStatus(OrderStatus.EM_ROTA, now);
				orderRepository.save(order);
			}
		});
		recordEvent("DELIVERY_STARTED", "DELIVERY", delivery.getId(), actor, deviceId, payload(event));
		recordChange("DELIVERY", delivery.getId(), "UPDATED", deliveryResponse(delivery), actor, deviceId);
	}

	private void applyDeliveryCompleted(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		Map<String, Object> payload = payload(event);
		Delivery delivery = deliveryFor(event);
		if (delivery.getStatus() == DeliveryStatus.CONCLUIDA || delivery.getStatus() == DeliveryStatus.PARCIAL) {
			return;
		}
		if (delivery.getStatus() == DeliveryStatus.CANCELADA) {
			throw ApiException.badRequest("DELIVERY_NOT_MUTABLE", "A entrega está cancelada.");
		}
		List<DeliveryItem> items = deliveryItemRepository.findByDelivery_Id(delivery.getId());
		for (DeliveryItem item : items) {
			item.deliver(item.getQuantityOrdered());
			deliveryItemRepository.save(item);
		}
		delivery.complete(DeliveryStatus.CONCLUIDA, now);
		deliveryRepository.save(delivery);
		orderRepository.findById(delivery.getOrderId()).ifPresent(order -> {
			order.changeStatus(OrderStatus.CONCLUIDA, now);
			orderRepository.save(order);
			recordChange("ORDER", order.getId(), "UPDATED",
					OrderResponse.from(order, orderItemRepository.findByOrder_Id(order.getId()).stream()
							.map(OrderItemResponse::from).toList()), actor, deviceId);
		});
		BigDecimal amount = decimal(payload.get("amount_collected"), BigDecimal.ZERO);
		if (amount.compareTo(BigDecimal.ZERO) > 0) {
			recordDeliveryPayment(deviceId, actor, delivery, amount, payload, now);
		}
		recordEvent("DELIVERY_COMPLETED", "DELIVERY", delivery.getId(), actor, deviceId, payload);
		recordChange("DELIVERY", delivery.getId(), "UPDATED", deliveryResponse(delivery), actor, deviceId);
	}

	private void applyDeliveryFailed(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		Map<String, Object> payload = payload(event);
		Delivery delivery = deliveryFor(event);
		if (delivery.getStatus() == DeliveryStatus.FALHADA) {
			return;
		}
		if (delivery.getStatus() == DeliveryStatus.CONCLUIDA || delivery.getStatus() == DeliveryStatus.CANCELADA) {
			throw ApiException.badRequest("DELIVERY_NOT_MUTABLE", "A entrega já foi concluída/cancelada.");
		}
		String reason = textOr(payload.get("reason"), textOr(payload.get("notes"), "Falha reportada offline"));
		delivery.fail(reason, now);
		deliveryRepository.save(delivery);
		deliveryOccurrenceRepository.save(new DeliveryOccurrence(UUID.randomUUID(), delivery.getId(),
				DeliveryOccurrenceType.FALHA, reason, actorId(actor), now));
		recordEvent("DELIVERY_FAILED", "DELIVERY", delivery.getId(), actor, deviceId, payload);
		recordChange("DELIVERY", delivery.getId(), "UPDATED", deliveryResponse(delivery), actor, deviceId);
	}

	private void applyDeliveryRescheduled(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		Map<String, Object> payload = payload(event);
		Delivery delivery = deliveryFor(event);
		if (delivery.getStatus() == DeliveryStatus.CONCLUIDA || delivery.getStatus() == DeliveryStatus.CANCELADA) {
			throw ApiException.badRequest("DELIVERY_NOT_MUTABLE", "A entrega já foi concluída/cancelada.");
		}
		Instant when = instant(payload.get("rescheduled_for"), instant(payload.get("occurred_at"), now));
		String reason = textOr(payload.get("reason"), textOr(payload.get("notes"), "Remarcação offline"));
		delivery.reschedule(when, reason, now);
		deliveryRepository.save(delivery);
		deliveryOccurrenceRepository.save(new DeliveryOccurrence(UUID.randomUUID(), delivery.getId(),
				DeliveryOccurrenceType.REMARCACAO, reason, actorId(actor), now));
		recordEvent("DELIVERY_RESCHEDULED", "DELIVERY", delivery.getId(), actor, deviceId, payload);
		recordChange("DELIVERY", delivery.getId(), "UPDATED", deliveryResponse(delivery), actor, deviceId);
	}

	// ------------------------------------------------------------------ finanças

	private void applyFinanceMovement(String deviceId, AuthenticatedUser actor, UUID actorId,
			SyncEventEnvelope event, UUID aggregateId, Instant now) {
		Map<String, Object> payload = payload(event);
		UUID id = uuidOr(payload.get("movement_id"), aggregateId);
		if (id == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "FINANCE_MOVEMENT_RECORDED sem movement_id.");
		}
		if (financeMovementRepository.existsById(id)) {
			return;
		}
		MovementType type = movementType(payload.get("movement_type"));
		if (type == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "Tipo de movimento inválido.");
		}
		BigDecimal amount = decimal(payload.get("amount"), null);
		if (amount == null || amount.compareTo(BigDecimal.ZERO) <= 0) {
			throw ApiException.badRequest("INVALID_AMOUNT", "O valor do movimento deve ser positivo.");
		}
		FinanceCategory category = category(textOr(payload.get("category"), "Geral"), type, now, actor, deviceId);
		FinanceMovement movement = new FinanceMovement(id, type, amount,
				instant(payload.get("occurred_at"), now), category.getId(),
				textOr(payload.get("description"), "Movimento offline"),
				paymentMethod(payload.get("payment_method")), text(payload.get("reference")),
				actorId, uuid(payload.get("client_id")), uuid(payload.get("order_id")), null, null,
				null, deviceId, bool(payload.get("created_offline")), now);
		financeMovementRepository.save(movement);
		recordEvent("FINANCE_MOVEMENT_CREATED", "FINANCE", id, actor, deviceId, payload);
		recordChange("FINANCIAL_MOVEMENT", id, "CREATED", FinanceMovementResponse.from(movement),
				actor, deviceId);
	}

	private void applyPayableCreated(String deviceId, AuthenticatedUser actor, UUID actorId,
			SyncEventEnvelope event, UUID aggregateId, Instant now) {
		Map<String, Object> payload = payload(event);
		UUID id = uuidOr(payload.get("payable_id"), aggregateId);
		if (id == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "PAYABLE_CREATED sem payable_id.");
		}
		if (payableRepository.existsById(id)) {
			return;
		}
		String name = text(payload.get("name"));
		BigDecimal estimated = decimal(payload.get("estimated_amount"), null);
		if (!StringUtils.hasText(name) || estimated == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "PAYABLE_CREATED exige name e estimated_amount.");
		}
		Instant dueInstant = instant(payload.get("due_date"), now);
		LocalDate due = dueInstant.atZone(ZoneOffset.UTC).toLocalDate();
		LocalDate alert = instant(payload.get("alert_date"), dueInstant).atZone(ZoneOffset.UTC).toLocalDate();
		int alertDaysBefore = Math.max(0, (int) java.time.temporal.ChronoUnit.DAYS.between(alert, due));
		FinanceCategory category = category(textOr(payload.get("category"), "Contas a pagar"),
				MovementType.SAIDA, now, actor, deviceId);
		PayableType type = payableType(payload.get("payable_type"));
		Payable payable = new Payable(id, name, textOr(payload.get("payee"), name), category.getId(), type,
				estimated, type == PayableType.FIXA ? estimated : null, due.getDayOfMonth(), null,
				alertDaysBefore, payableRecurrence(payload.get("recurrence")), due, null, actorId,
				text(payload.get("notes")), now);
		payableRepository.save(payable);
		PayableOccurrenceStatus status = due.isBefore(today()) ? PayableOccurrenceStatus.VENCIDA
				: (alert.isBefore(today()) ? PayableOccurrenceStatus.A_VENCER : PayableOccurrenceStatus.PENDENTE);
		PayableOccurrence occurrence = new PayableOccurrence(UUID.randomUUID(), id, YearMonth.from(due).toString(),
				due, alert, estimated, status, now);
		payableOccurrenceRepository.save(occurrence);
		recordEvent("PAYABLE_CREATED", "FINANCE", id, actor, deviceId, payload);
		recordChange("PAYABLE", id, "CREATED", PayableResponse.from(payable), actor, deviceId);
		recordChange("PAYABLE_OCCURRENCE", occurrence.getId(), "CREATED",
				PayableOccurrenceResponse.from(occurrence), actor, deviceId);
	}

	private void applyPayablePaid(String deviceId, AuthenticatedUser actor, UUID actorId,
			SyncEventEnvelope event, Instant now) {
		Map<String, Object> payload = payload(event);
		UUID payableId = uuidOr(payload.get("payable_id"), event.aggregateId());
		if (payableId == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "PAYABLE_PAID sem payable_id.");
		}
		Payable payable = payableRepository.findById(payableId)
				.orElseThrow(() -> ApiException.notFound("PAYABLE_NOT_FOUND", "Conta a pagar não encontrada."));
		List<PayableOccurrence> occurrences = payableOccurrenceRepository
				.findByPayableIdOrderByDueDateDesc(payableId);
		PayableOccurrence occurrence = occurrences.stream()
				.filter(o -> o.getStatus() == PayableOccurrenceStatus.PENDENTE
						|| o.getStatus() == PayableOccurrenceStatus.A_VENCER
						|| o.getStatus() == PayableOccurrenceStatus.VENCIDA)
				.findFirst().orElse(occurrences.isEmpty() ? null : occurrences.get(0));
		if (occurrence == null) {
			throw ApiException.badRequest("OCCURRENCE_NOT_FOUND", "A conta não tem ocorrências para pagar.");
		}
		BigDecimal amount = decimal(payload.get("paid_amount"), null);
		if (amount == null || amount.compareTo(BigDecimal.ZERO) <= 0) {
			throw ApiException.badRequest("INVALID_AMOUNT", "O valor pago deve ser positivo.");
		}
		Instant paidAt = instant(payload.get("occurred_at"), now);
		BigDecimal newPaid = occurrence.getPaidAmount().add(amount);
		PayableOccurrenceStatus newStatus = newPaid.compareTo(occurrence.getExpectedAmount()) >= 0
				? PayableOccurrenceStatus.PAGA
				: (occurrence.getDueDate().isBefore(today()) ? PayableOccurrenceStatus.VENCIDA
						: PayableOccurrenceStatus.PENDENTE);
		occurrence.pay(amount, paidAt, newStatus, now);
		payableOccurrenceRepository.save(occurrence);

		UUID movementId = uuidOr(payload.get("movement_id"), UUID.randomUUID());
		FinanceMovement movement = new FinanceMovement(movementId, MovementType.SAIDA, amount, paidAt,
				payable.getCategoryId(), "Pagamento conta a pagar: " + payable.getName(),
				paymentMethod(payload.get("payment_method")), text(payload.get("reference")), actorId,
				null, null, null, occurrence.getId(), null, deviceId, true, now);
		financeMovementRepository.save(movement);
		recordEvent("PAYABLE_PAID", "FINANCE", occurrence.getId(), actor, deviceId, payload);
		recordChange("PAYABLE_OCCURRENCE", occurrence.getId(), "UPDATED",
				PayableOccurrenceResponse.from(occurrence), actor, deviceId);
		recordChange("FINANCIAL_MOVEMENT", movementId, "CREATED", FinanceMovementResponse.from(movement),
				actor, deviceId);
	}

	// ------------------------------------------------------------------ garrafões

	private void applyBottleMovement(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		Map<String, Object> payload = payload(event);
		String code = text(payload.get("bottle_code"));
		if (!StringUtils.hasText(code)) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "BOTTLE_MOVEMENT_RECORDED exige bottle_code.");
		}
		Bottle bottle = bottleRepository.findFirstByCodeAndDeletedAtIsNull(code.trim())
				.orElseThrow(() -> ApiException.notFound("BOTTLE_NOT_FOUND",
						"Garrafão não encontrado: " + code));
		HolderType fromType = holderType(payload.get("from_holder_type"));
		HolderType toType = holderType(payload.get("to_holder_type"));
		BottleState toState = bottleState(payload.get("state"));
		if (fromType == null || toType == null || toState == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "Movimento de garrafão incompleto.");
		}
		BottleMovementType movementType = "ADJUSTMENT".equalsIgnoreCase(text(payload.get("movement_type")))
				? BottleMovementType.ADJUSTMENT : bottleMovementType(fromType, toType);
		UUID toHolderId = uuid(payload.get("to_holder_id"));
		if (toType == HolderType.ENTREGADOR && toHolderId == null && actor != null) {
			toHolderId = actor.id();
		}
		BottleMoveRequest request = new BottleMoveRequest(List.of(bottle.getId()), movementType, toState,
				toType, toHolderId, uuid(payload.get("correlation_id")),
				textOr(payload.get("notes"), "Movimento offline"), text(payload.get("notes")));
		BottleMoveResult result = bottleService.move(request, actor, deviceId);
		recordEvent("BOTTLE_MOVED", "BOTTLE", bottle.getId(), actor, deviceId, payload);
		recordChange("BOTTLE", bottle.getId(), "UPDATED", BottleResponse.from(bottle), actor, deviceId);
		if (result == null) {
			return;
		}
	}

	// ------------------------------------------------- cancelamento e subscrições

	private void applyDeliveryCancelled(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event) {
		requireManager(actor);
		Delivery delivery = deliveryFor(event);
		if (delivery.getStatus() == DeliveryStatus.CANCELADA) {
			return;
		}
		deliveryService.cancel(delivery.getId(), textOr(payload(event).get("reason"), "Cancelada"), actor, deviceId);
	}

	private void applyPlanSaved(AuthenticatedUser actor, SyncEventEnvelope event) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("plan_id"), event.aggregateId()), "plan_id");
		String name = text(p.get("name"));
		if (!StringUtils.hasText(name)) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "PLAN_SAVED exige name.");
		}
		subscriptionService.upsertPlan(id, new PlanRequest(name, Math.max(1, integer(p.get("refills_per_cycle"), 1)),
				Math.max(1, integer(p.get("interval_days"), 1)), Math.max(1, integer(p.get("bottles_per_refill"), 1)),
				decimal(p.get("price"), BigDecimal.ZERO), p.get("active") == null || bool(p.get("active"))));
	}

	private void applyPromotionSaved(AuthenticatedUser actor, SyncEventEnvelope event) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("promotion_id"), event.aggregateId()), "promotion_id");
		String name = text(p.get("name"));
		if (!StringUtils.hasText(name)) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "PROMOTION_SAVED exige name.");
		}
		subscriptionService.upsertPromotion(id, new PromotionRequest(name, decimal(p.get("discount_percent"),
				BigDecimal.ZERO), Math.max(0, integer(p.get("free_refills"), 0)), day(p.get("starts_on")),
				day(p.get("ends_on")), p.get("active") == null || bool(p.get("active"))));
	}

	private void applySubscriptionCreated(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event) {
		// O operador também vende subscrições (loja e porta-a-porta).
		if (actor == null || !actor.hasAnyRole("ADMIN", "MANAGER", "OPERATOR")) {
			throw ApiException.forbidden("FORBIDDEN", "Sem permissão para vender subscrições.");
		}
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("subscription_id"), event.aggregateId()), "subscription_id");
		subscriptionService.subscribe(id, new SubscribeRequest(required(uuid(p.get("client_id")), "client_id"),
				required(uuid(p.get("plan_id")), "plan_id"), uuid(p.get("promotion_id")), day(p.get("starts_on"))),
				actor, deviceId);
	}

	private void applySubscriptionEnded(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("subscription_id"), event.aggregateId()), "subscription_id");
		subscriptionService.end(id, new EndRequest(textOr(p.get("reason"), "Não renovou")), actor, deviceId);
	}

	private void applySubscriptionExtra(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("subscription_id"), event.aggregateId()), "subscription_id");
		LocalDate date = day(p.get("date"));
		if (date == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "SUBSCRIPTION_EXTRA exige date.");
		}
		Integer bottles = p.get("bottles") == null ? null : Math.max(1, integer(p.get("bottles"), 1));
		subscriptionService.extra(id, new ExtraRequest(date, bottles), actor, deviceId);
	}

	// ------------------------------------------------------------------------ SMS

	private void applySmsQueued(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event) {
		if (actor == null || !actor.hasAnyRole("ADMIN", "MANAGER", "OPERATOR")) {
			throw ApiException.forbidden("FORBIDDEN", "Sem permissão para enviar SMS.");
		}
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("sms_id"), event.aggregateId()), "sms_id");
		smsService.queue(id, uuid(p.get("client_id")), text(p.get("phone")), text(p.get("text")), actor.id(),
				deviceId);
	}

	// ------------------------------------------------------- produtos e categorias

	private void applyProductSaved(AuthenticatedUser actor, SyncEventEnvelope event) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("product_id"), event.aggregateId()), "product_id");
		String name = text(p.get("name"));
		BigDecimal price = decimal(p.get("unit_price"), BigDecimal.ZERO);
		if (!StringUtils.hasText(name) || price.signum() <= 0) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "PRODUCT_SAVED exige nome e preço.");
		}
		productService.upsert(id, new com.jolaju.backend.product.dto.ProductRequest(name, text(p.get("size_label")),
				price, p.get("active") == null || bool(p.get("active"))));
	}

	private void applyCategorySaved(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("category_id"), event.aggregateId()), "category_id");
		String name = text(p.get("name"));
		MovementType type = movementType(p.get("type"));
		if (!StringUtils.hasText(name) || type == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "FINANCE_CATEGORY_SAVED exige nome e tipo.");
		}
		financeService.upsertCategory(id, name, type, p.get("active") == null || bool(p.get("active")), actor,
				deviceId);
	}

	// ------------------------------------------------------------------ entregadores

	private void applyCourierCreated(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("user_id"), event.aggregateId()), "user_id");
		String username = text(p.get("username"));
		String fullName = text(p.get("full_name"));
		String password = text(p.get("password"));
		if (!StringUtils.hasText(username) || !StringUtils.hasText(fullName) || password == null
				|| password.length() < 6) {
			throw ApiException.badRequest("INVALID_PAYLOAD",
					"Indique utilizador, nome e uma palavra-passe com pelo menos 6 caracteres.");
		}
		if (!username.trim().matches("^[A-Za-z0-9._-]{3,60}$")) {
			throw ApiException.badRequest("INVALID_USERNAME",
					"Use apenas letras, números, ponto, hífen ou sublinhado (3 a 60).");
		}
		userAdminService.create(id, new com.jolaju.backend.user.dto.CreateUserRequest(username.trim(),
				fullName.trim(), text(p.get("email")), password,
				StringUtils.hasText(text(p.get("role"))) ? java.util.Set.of(text(p.get("role"))) : null), actor, deviceId);
	}

	private void applyCourierUpdated(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("user_id"), event.aggregateId()), "user_id");
		String status = text(p.get("status"));
		String role = text(p.get("role"));
		userAdminService.update(id, new com.jolaju.backend.user.dto.UpdateUserRequest(text(p.get("full_name")),
				null, StringUtils.hasText(role) ? java.util.Set.of(role.trim()) : null, StringUtils.hasText(status)
						? com.jolaju.backend.user.UserStatus.valueOf(status.trim().toUpperCase()) : null,
				text(p.get("username"))),
				actor, deviceId);
	}

	private void applyBottleUpdated(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("bottle_id"), event.aggregateId()), "bottle_id");
		String condition = text(p.get("condition"));
		com.jolaju.backend.bottle.BottleCondition parsed = null;
		if (StringUtils.hasText(condition)) {
			try {
				parsed = com.jolaju.backend.bottle.BottleCondition.valueOf(condition.trim().toUpperCase());
			}
			catch (IllegalArgumentException exception) {
				throw ApiException.badRequest("INVALID_PAYLOAD", "Condição inválida: " + condition);
			}
		}
		BottleResponse updated = bottleService.updateBottle(id,
				new com.jolaju.backend.bottle.dto.BottleUpdateRequest(text(p.get("code")),
						uuid(p.get("bottle_type_id")), parsed), actor, deviceId);
		recordChange("BOTTLE", id, "UPDATED", updated, actor, deviceId);
	}

	/** Já apagado: nada a fazer. */
	private void applyBottleDeleted(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("bottle_id"), event.aggregateId()), "bottle_id");
		bottleRepository.findById(id).filter(b -> b.getDeletedAt() == null).ifPresent(b -> {
			bottleService.deleteBottle(id, actor, deviceId);
			recordChange("BOTTLE", id, "DELETED", deletedData(id, Instant.now()), actor, deviceId);
		});
	}

	// ------------------------------------------------------- alterar e apagar

	/** Corrige a encomenda: quantidade, total, descrição, notas e data da entrega. */
	private void applyOrderUpdated(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("order_id"), event.aggregateId()), "order_id");
		Order order = orderRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("ORDER_NOT_FOUND", "Encomenda não encontrada."));
		BigDecimal total = decimal(p.get("total_amount"), order.getTotalAmount());
		if (total.signum() < 0) {
			throw ApiException.badRequest("INVALID_AMOUNT", "O valor não pode ser negativo.");
		}
		order.update(order.getAddressSnapshot(), order.getDeliveryWindow(),
				p.containsKey("notes") ? text(p.get("notes")) : order.getNotes(), total, now);
		orderRepository.save(order);
		List<OrderItem> items = orderItemRepository.findByOrder_Id(id);
		Integer quantity = p.get("bottles_full") == null ? null : Math.max(1, integer(p.get("bottles_full"), 1));
		String description = text(p.get("description"));
		if (!items.isEmpty() && (quantity != null || description != null)) {
			OrderItem item = items.get(0);
			int q = quantity == null ? item.getQuantity() : quantity;
			BigDecimal unit = total.divide(BigDecimal.valueOf(q), 2, RoundingMode.HALF_UP);
			item.update(description == null ? item.getDescription() : description, q, unit);
			orderItemRepository.save(item);
		}
		deliveryRepository.findByOrderId(id).ifPresent(delivery -> {
			boolean open = delivery.getStatus() == DeliveryStatus.PENDENTE
					|| delivery.getStatus() == DeliveryStatus.REMARCADA;
			Instant when = instant(p.get("scheduled_at"), null);
			if (open && when != null) {
				delivery.schedule(when, now);
			}
			if (open && quantity != null) {
				for (DeliveryItem di : deliveryItemRepository.findByDelivery_Id(delivery.getId())) {
					di.reorder(description == null ? di.getDescription() : description, quantity);
					deliveryItemRepository.save(di);
				}
			}
			deliveryRepository.save(delivery);
			recordChange("DELIVERY", delivery.getId(), "UPDATED",
					deliveryContext.enrich(DeliveryResponse.from(delivery,
							deliveryItemRepository.findByDelivery_Id(delivery.getId()).stream()
									.map(DeliveryItemResponse::from).toList(), List.of())),
					actor, deviceId);
		});
		recordEvent("ORDER_UPDATED", "ORDER", id, actor, deviceId, p);
		recordChange("ORDER", id, "UPDATED", OrderResponse.from(order,
				orderItemRepository.findByOrder_Id(id).stream().map(OrderItemResponse::from).toList()),
				actor, deviceId);
	}

	/** Apaga a encomenda e a entrega dela. Os pagamentos ficam nas finanças. */
	private void applyOrderDeleted(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("order_id"), event.aggregateId()), "order_id");
		deliveryRepository.findByOrderId(id).ifPresent(delivery -> {
			deliveryRepository.delete(delivery);
			recordChange("DELIVERY", delivery.getId(), "DELETED", deletedData(delivery.getId(), now), actor,
					deviceId);
		});
		orderRepository.findById(id).ifPresent(order -> {
			orderRepository.delete(order);
			recordEvent("ORDER_DELETED", "ORDER", id, actor, deviceId, Map.of("orderId", id));
			recordChange("ORDER", id, "DELETED", deletedData(id, now), actor, deviceId);
		});
	}

	private void applyMovementUpdated(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("movement_id"), event.aggregateId()), "movement_id");
		FinanceMovement movement = financeMovementRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("MOVEMENT_NOT_FOUND", "Movimento não encontrado."));
		BigDecimal amount = decimal(p.get("amount"), movement.getAmount());
		if (amount.signum() <= 0) {
			throw ApiException.badRequest("INVALID_AMOUNT", "O valor do movimento deve ser positivo.");
		}
		UUID categoryId = StringUtils.hasText(text(p.get("category")))
				? category(text(p.get("category")), movement.getMovementType(), now, actor, deviceId).getId()
				: movement.getCategoryId();
		movement.update(amount, instant(p.get("occurred_at"), movement.getOccurredAt()), categoryId,
				textOr(p.get("description"), movement.getDescription()),
				p.get("payment_method") == null ? movement.getPaymentMethod() : paymentMethod(p.get("payment_method")),
				p.containsKey("reference") ? text(p.get("reference")) : movement.getReference());
		financeMovementRepository.save(movement);
		recordEvent("FINANCE_MOVEMENT_UPDATED", "FINANCE", id, actor, deviceId, p);
		recordChange("FINANCIAL_MOVEMENT", id, "UPDATED", FinanceMovementResponse.from(movement), actor, deviceId);
	}

	private void applyMovementDeleted(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("movement_id"), event.aggregateId()), "movement_id");
		financeMovementRepository.findById(id).ifPresent(movement -> {
			financeMovementRepository.delete(movement);
			recordEvent("FINANCE_MOVEMENT_DELETED", "FINANCE", id, actor, deviceId, Map.of("movementId", id));
			recordChange("FINANCIAL_MOVEMENT", id, "DELETED", deletedData(id, now), actor, deviceId);
		});
	}

	/** Os movimentos antigos da categoria ficam; só a categoria sai das listas. */
	private void applyCategoryDeleted(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("category_id"), event.aggregateId()), "category_id");
		financeCategoryRepository.findById(id).ifPresent(category -> {
			financeCategoryRepository.delete(category);
			recordEvent("FINANCE_CATEGORY_DELETED", "FINANCE", id, actor, deviceId, Map.of("categoryId", id));
			recordChange("FINANCE_CATEGORY", id, "DELETED", deletedData(id, now), actor, deviceId);
		});
	}

	/** Nome, beneficiário, notas e o valor/prazo das ocorrências por pagar. */
	private void applyPayableUpdated(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("payable_id"), event.aggregateId()), "payable_id");
		Payable payable = payableRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("PAYABLE_NOT_FOUND", "Conta a pagar não encontrada."));
		String name = textOr(p.get("name"), payable.getName());
		BigDecimal estimated = decimal(p.get("estimated_amount"), payable.getEstimatedAmount());
		if (estimated.signum() < 0) {
			throw ApiException.badRequest("INVALID_AMOUNT", "O valor não pode ser negativo.");
		}
		LocalDate due = p.get("due_date") == null ? null
				: instant(p.get("due_date"), now).atZone(ZoneOffset.UTC).toLocalDate();
		payable.update(name, textOr(p.get("payee"), payable.getPayee()), payable.getCategoryId(),
				payable.getPayableType(), estimated,
				payable.getFixedAmount() == null ? null : estimated,
				due == null ? payable.getDueDay() : due.getDayOfMonth(), payable.getAlertDay(),
				payable.getAlertDaysBefore(), payable.getRecurrence(), payable.getStartDate(), payable.getEndDate(),
				payable.getResponsibleId(), p.containsKey("notes") ? text(p.get("notes")) : payable.getNotes(), now);
		payableRepository.save(payable);
		recordChange("PAYABLE", id, "UPDATED", PayableResponse.from(payable), actor, deviceId);
		// A data muda só no vencimento editado (ou no primeiro em aberto).
		UUID occurrenceId = uuid(p.get("occurrence_id"));
		List<PayableOccurrence> open = payableOccurrenceRepository.findByPayableIdAndStatusInOrderByDueDateAsc(
				id, List.of(PayableOccurrenceStatus.PENDENTE, PayableOccurrenceStatus.A_VENCER,
						PayableOccurrenceStatus.VENCIDA));
		if (due != null && occurrenceId != null) {
			open = open.stream().sorted((a, b) -> Boolean.compare(!a.getId().equals(occurrenceId),
					!b.getId().equals(occurrenceId))).toList();
		}
		for (PayableOccurrence occurrence : open) {
			LocalDate newDue = due == null ? occurrence.getDueDate() : due;
			long before = java.time.temporal.ChronoUnit.DAYS.between(occurrence.getAlertDate(), occurrence.getDueDate());
			occurrence.reschedule(newDue, newDue.minusDays(Math.max(0, before)), estimated, now);
			payableOccurrenceRepository.save(occurrence);
			recordChange("PAYABLE_OCCURRENCE", occurrence.getId(), "UPDATED",
					PayableOccurrenceResponse.from(occurrence), actor, deviceId);
			if (due != null) {
				break;
			}
		}
		recordEvent("PAYABLE_UPDATED", "FINANCE", id, actor, deviceId, p);
	}

	/** Apaga a conta e as ocorrências; os pagamentos já feitos ficam nos movimentos. */
	private void applyPayableDeleted(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event,
			Instant now) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("payable_id"), event.aggregateId()), "payable_id");
		for (PayableOccurrence occurrence : payableOccurrenceRepository.findByPayableIdOrderByDueDateDesc(id)) {
			payableOccurrenceRepository.delete(occurrence);
			recordChange("PAYABLE_OCCURRENCE", occurrence.getId(), "DELETED", deletedData(occurrence.getId(), now),
					actor, deviceId);
		}
		payableRepository.findById(id).ifPresent(payable -> {
			payableRepository.delete(payable);
			recordEvent("PAYABLE_DELETED", "FINANCE", id, actor, deviceId, Map.of("payableId", id));
			recordChange("PAYABLE", id, "DELETED", deletedData(id, now), actor, deviceId);
		});
	}

	/** Planos, promoções, produtos e subscrições: apaga e avisa as apps. Já apagado: nada a fazer. */
	private void applySimpleDelete(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event, Instant now,
			String field, String entityType, java.util.function.Function<UUID, Boolean> delete) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get(field), event.aggregateId()), field);
		if (Boolean.TRUE.equals(delete.apply(id))) {
			recordEvent(entityType + "_DELETED", entityType, id, actor, deviceId, Map.of("id", id));
			recordChange(entityType, id, "DELETED", deletedData(id, now), actor, deviceId);
		}
	}

	private static Map<String, Object> deletedData(UUID id, Instant when) {
		return Map.of("id", id, "deletedAt", when);
	}

	/** Apaga a conta; os registos que fez ficam sem autor. Já apagada: nada a fazer. */
	private void applyCourierDeleted(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("user_id"), event.aggregateId()), "user_id");
		if (userRepository.existsById(id)) {
			userAdminService.delete(id, actor, deviceId);
		}
	}

	private void applyCourierPassword(String deviceId, AuthenticatedUser actor, SyncEventEnvelope event) {
		requireManager(actor);
		Map<String, Object> p = payload(event);
		UUID id = required(uuidOr(p.get("user_id"), event.aggregateId()), "user_id");
		String password = text(p.get("password"));
		if (password == null || password.length() < 6) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "A palavra-passe tem de ter pelo menos 6 caracteres.");
		}
		userAdminService.resetPassword(id, password, actor, deviceId);
	}

	private void requireManager(AuthenticatedUser actor) {
		if (actor == null || !(actor.hasRole("ADMIN") || actor.hasRole("MANAGER"))) {
			throw ApiException.forbidden("FORBIDDEN", "Só a gestão pode fazer esta operação.");
		}
	}

	private static UUID required(UUID value, String field) {
		if (value == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "Falta " + field + ".");
		}
		return value;
	}

	private LocalDate day(Object value) {
		String text = text(value);
		if (!StringUtils.hasText(text)) {
			return null;
		}
		try {
			return LocalDate.parse(text.trim().length() > 10 ? text.trim().substring(0, 10) : text.trim());
		}
		catch (RuntimeException exception) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "Data inválida: " + text);
		}
	}

	// ------------------------------------------------------------------ auxiliares

	private Delivery deliveryFor(SyncEventEnvelope event) {
		Map<String, Object> payload = payload(event);
		UUID id = uuidOr(payload.get("delivery_id"), event.aggregateId());
		if (id == null) {
			throw ApiException.badRequest("INVALID_PAYLOAD", "Evento de entrega sem delivery_id.");
		}
		return deliveryRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("DELIVERY_NOT_FOUND", "Entrega não encontrada."));
	}

	private void recordDeliveryPayment(String deviceId, AuthenticatedUser actor, Delivery delivery,
			BigDecimal amount, Map<String, Object> payload, Instant now) {
		FinanceCategory category = category("Venda de água", MovementType.ENTRADA, now, actor, deviceId);
		UUID movementId = UUID.randomUUID();
		FinanceMovement movement = new FinanceMovement(movementId, MovementType.ENTRADA, amount, now,
				category.getId(), "Pagamento entrega " + delivery.getCode(),
				paymentMethod(payload.get("payment_method")), text(payload.get("payment_reference")),
				actorId(actor), null, delivery.getOrderId(), delivery.getId(), null, null, deviceId,
				true, now);
		financeMovementRepository.save(movement);
		recordEvent("PAYMENT_RECEIVED", "DELIVERY", delivery.getId(), actor, deviceId,
				Map.of("deliveryId", delivery.getId(), "amount", amount.toPlainString()));
		recordChange("FINANCIAL_MOVEMENT", movementId, "CREATED", FinanceMovementResponse.from(movement),
				actor, deviceId);
	}

	private FinanceCategory category(String name, MovementType type, Instant now, AuthenticatedUser actor,
			String deviceId) {
		return financeCategoryRepository.findByNameIgnoreCaseAndType(name, type).orElseGet(() -> {
			FinanceCategory created = financeCategoryRepository.save(new FinanceCategory(UUID.randomUUID(),
					name, type, true, now));
			// Publicada no change feed para os clientes resolverem o nome da categoria.
			recordChange("FINANCE_CATEGORY", created.getId(), "CREATED", FinanceCategoryResponse.from(created),
					actor, deviceId);
			return created;
		});
	}

	private void recordEvent(String type, String aggregateType, UUID aggregateId, AuthenticatedUser actor,
			String deviceId, Map<String, Object> payload) {
		eventRecorder.record(type, aggregateType, aggregateId, actor, deviceId, new LinkedHashMap<>(payload));
	}

	private void recordChange(String entityType, UUID entityId, String operation, Object data,
			AuthenticatedUser actor, String deviceId) {
		changeRecorder.record(entityType, entityId, operation, data, actor == null ? null : actor.id(), deviceId);
	}

	private DeliveryResponse deliveryResponse(Delivery delivery) {
		List<DeliveryItemResponse> items = deliveryItemRepository.findByDelivery_Id(delivery.getId()).stream()
				.map(DeliveryItemResponse::from).toList();
		List<DeliveryOccurrenceResponse> occurrences = deliveryOccurrenceRepository
				.findByDeliveryIdOrderByCreatedAtDesc(delivery.getId()).stream()
				.map(DeliveryOccurrenceResponse::from).toList();
		return deliveryContext.enrich(DeliveryResponse.from(delivery, items, occurrences));
	}

	private UUID courierId(AuthenticatedUser actor) {
		return actor != null && actor.hasRole("COURIER") ? actor.id() : null;
	}

	private UUID actorId(AuthenticatedUser actor) {
		return actor == null ? null : actor.id();
	}

	private Map<String, Object> payload(SyncEventEnvelope event) {
		return event.payload() == null ? Map.of() : event.payload();
	}

	@SuppressWarnings("unchecked")
	private Map<String, Object> map(Object value) {
		return value instanceof Map<?, ?> raw ? (Map<String, Object>) raw : Map.of();
	}

	private ClientStatus clientStatus(Object value, ClientStatus fallback) {
		String code = text(value);
		if (!StringUtils.hasText(code)) {
			return fallback;
		}
		return ClientStatus.from(code);
	}

	private ClientSource clientSource(Object value) {
		String code = text(value);
		if (!StringUtils.hasText(code)) {
			return ClientSource.WINDOWS;
		}
		try {
			return ClientSource.valueOf(code.trim().toUpperCase());
		}
		catch (IllegalArgumentException exception) {
			return ClientSource.OUTRO;
		}
	}

	private ResidenceType residence(Object value) {
		String code = text(value);
		if (!StringUtils.hasText(code)) {
			return ResidenceType.CASA;
		}
		try {
			return ResidenceType.valueOf(code.trim().toUpperCase());
		}
		catch (IllegalArgumentException exception) {
			return ResidenceType.OUTRO;
		}
	}

	private OrderStatus orderStatus(Object value) {
		String code = text(value);
		if (!StringUtils.hasText(code)) {
			return null;
		}
		return switch (code.trim().toUpperCase()) {
			case "NOVA", "RASCUNHO" -> OrderStatus.RASCUNHO;
			case "CONFIRMADA" -> OrderStatus.CONFIRMADA;
			case "EM_PREPARACAO" -> OrderStatus.EM_PREPARACAO;
			case "EM_ENTREGA", "EM_ROTA" -> OrderStatus.EM_ROTA;
			case "CONCLUIDA" -> OrderStatus.CONCLUIDA;
			case "CANCELADA" -> OrderStatus.CANCELADA;
			default -> null;
		};
	}

	private MovementType movementType(Object value) {
		String code = text(value);
		if (!StringUtils.hasText(code)) {
			return null;
		}
		try {
			return MovementType.valueOf(code.trim().toUpperCase());
		}
		catch (IllegalArgumentException exception) {
			return null;
		}
	}

	private PaymentMethod paymentMethod(Object value) {
		String code = text(value);
		if (!StringUtils.hasText(code)) {
			return PaymentMethod.DINHEIRO;
		}
		if ("MULTICAXA".equalsIgnoreCase(code.trim())) {
			return PaymentMethod.MULTICAIXA;
		}
		try {
			return PaymentMethod.valueOf(code.trim().toUpperCase());
		}
		catch (IllegalArgumentException exception) {
			return PaymentMethod.OUTRO;
		}
	}

	private PayableType payableType(Object value) {
		String code = text(value);
		if (!StringUtils.hasText(code)) {
			return PayableType.PONTUAL;
		}
		try {
			return PayableType.valueOf(code.trim().toUpperCase());
		}
		catch (IllegalArgumentException exception) {
			return PayableType.PONTUAL;
		}
	}

	private PayableRecurrence payableRecurrence(Object value) {
		String code = text(value);
		if (!StringUtils.hasText(code)) {
			return PayableRecurrence.NENHUMA;
		}
		try {
			return PayableRecurrence.valueOf(code.trim().toUpperCase());
		}
		catch (IllegalArgumentException exception) {
			return PayableRecurrence.NENHUMA;
		}
	}

	private HolderType holderType(Object value) {
		String code = text(value);
		if (!StringUtils.hasText(code)) {
			return null;
		}
		try {
			return HolderType.valueOf(code.trim().toUpperCase());
		}
		catch (IllegalArgumentException exception) {
			return null;
		}
	}

	private BottleState bottleState(Object value) {
		String code = text(value);
		if (!StringUtils.hasText(code)) {
			return null;
		}
		try {
			return BottleState.valueOf(code.trim().toUpperCase());
		}
		catch (IllegalArgumentException exception) {
			return null;
		}
	}

	private BottleMovementType bottleMovementType(HolderType from, HolderType to) {
		if (from == HolderType.CLIENTE && to == HolderType.ENTREGADOR) {
			return BottleMovementType.COLLECT_EMPTY;
		}
		if (from == HolderType.ARMAZEM && to == HolderType.ENTREGADOR) {
			return BottleMovementType.LOAD_TO_COURIER;
		}
		if (from == HolderType.ENTREGADOR && to == HolderType.CLIENTE) {
			return BottleMovementType.DELIVER_TO_CLIENT;
		}
		if (to == HolderType.ARMAZEM) {
			return BottleMovementType.RETURN_TO_WAREHOUSE;
		}
		return BottleMovementType.ADJUSTMENT;
	}

	private LocalDate today() {
		return LocalDate.now(ZoneOffset.UTC);
	}

	private String text(Object value) {
		return value == null ? null : value.toString();
	}

	private String textOr(Object value, String fallback) {
		String text = text(value);
		return StringUtils.hasText(text) ? text.trim() : fallback;
	}

	private String trim(String value) {
		return StringUtils.hasText(value) ? value.trim() : null;
	}

	private UUID uuid(Object value) {
		if (value == null) {
			return null;
		}
		if (value instanceof UUID id) {
			return id;
		}
		String text = value.toString().trim();
		if (!StringUtils.hasText(text)) {
			return null;
		}
		try {
			return UUID.fromString(text);
		}
		catch (IllegalArgumentException exception) {
			return null;
		}
	}

	private UUID uuidOr(Object value, UUID fallback) {
		UUID parsed = uuid(value);
		return parsed == null ? fallback : parsed;
	}

	private Instant instant(Object value, Instant fallback) {
		if (value == null) {
			return fallback;
		}
		if (value instanceof Instant instant) {
			return instant;
		}
		String text = value.toString().trim();
		if (!StringUtils.hasText(text)) {
			return fallback;
		}
		try {
			return Instant.parse(text);
		}
		catch (RuntimeException exception) {
			try {
				return java.time.OffsetDateTime.parse(text).toInstant();
			}
			catch (RuntimeException ignored) {
				return fallback;
			}
		}
	}

	private BigDecimal decimal(Object value, BigDecimal fallback) {
		if (value == null) {
			return fallback;
		}
		if (value instanceof BigDecimal decimal) {
			return decimal;
		}
		if (value instanceof Number number) {
			return BigDecimal.valueOf(number.doubleValue());
		}
		try {
			return new BigDecimal(value.toString());
		}
		catch (NumberFormatException exception) {
			return fallback;
		}
	}

	private int integer(Object value, int fallback) {
		if (value instanceof Number number) {
			return number.intValue();
		}
		try {
			return Integer.parseInt(String.valueOf(value));
		}
		catch (NumberFormatException exception) {
			return fallback;
		}
	}

	private boolean bool(Object value) {
		if (value instanceof Boolean bool) {
			return bool;
		}
		return value != null && Boolean.parseBoolean(value.toString());
	}
}
