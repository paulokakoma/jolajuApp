package com.jolaju.backend.order;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

import com.jolaju.backend.client.ClientRepository;
import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.common.api.PageResponse;
import com.jolaju.backend.event.EventRecorder;
import com.jolaju.backend.order.dto.OrderItemRequest;
import com.jolaju.backend.order.dto.OrderItemResponse;
import com.jolaju.backend.order.dto.OrderRequest;
import com.jolaju.backend.order.dto.OrderResponse;
import com.jolaju.backend.order.dto.OrderStatusRequest;
import com.jolaju.backend.product.Product;
import com.jolaju.backend.product.ProductRepository;
import com.jolaju.backend.security.AuthenticatedUser;
import com.jolaju.backend.sequence.CodeSequenceService;
import com.jolaju.backend.sync.SyncChangeRecorder;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

@Service
public class OrderService {

	private static final Map<OrderStatus, Set<OrderStatus>> TRANSITIONS = Map.of(
			OrderStatus.RASCUNHO, Set.of(OrderStatus.CONFIRMADA, OrderStatus.CANCELADA),
			OrderStatus.CONFIRMADA, Set.of(OrderStatus.EM_PREPARACAO, OrderStatus.EM_ROTA, OrderStatus.CANCELADA),
			OrderStatus.EM_PREPARACAO, Set.of(OrderStatus.EM_ROTA, OrderStatus.CANCELADA),
			OrderStatus.EM_ROTA, Set.of(OrderStatus.CONCLUIDA, OrderStatus.CANCELADA),
			OrderStatus.CONCLUIDA, Set.of(),
			OrderStatus.CANCELADA, Set.of());

	private final OrderRepository orderRepository;
	private final OrderItemRepository itemRepository;
	private final ClientRepository clientRepository;
	private final ProductRepository productRepository;
	private final CodeSequenceService codeSequenceService;
	private final EventRecorder eventRecorder;
	private final SyncChangeRecorder changeRecorder;

	public OrderService(OrderRepository orderRepository, OrderItemRepository itemRepository,
			ClientRepository clientRepository, ProductRepository productRepository,
			CodeSequenceService codeSequenceService, EventRecorder eventRecorder,
			SyncChangeRecorder changeRecorder) {
		this.orderRepository = orderRepository;
		this.itemRepository = itemRepository;
		this.clientRepository = clientRepository;
		this.productRepository = productRepository;
		this.codeSequenceService = codeSequenceService;
		this.eventRecorder = eventRecorder;
		this.changeRecorder = changeRecorder;
	}

	@Transactional
	public OrderResponse create(OrderRequest request, AuthenticatedUser actor, String deviceId) {
		clientRepository.findById(request.clientId())
				.orElseThrow(() -> ApiException.notFound("CLIENT_NOT_FOUND", "Cliente não encontrado."));
		Instant now = Instant.now();
		Order order = new Order(UUID.randomUUID(), codeSequenceService.nextOrderCode(), request.clientId(),
				OrderStatus.CONFIRMADA, request.addressSnapshot().trim(), trim(request.deliveryWindow()),
				trim(request.notes()), BigDecimal.ZERO,
				request.source() == null ? OrderSource.SISTEMA : request.source(),
				actor == null ? null : actor.id(), now);
		List<OrderItem> items = buildItems(order, request.items());
		BigDecimal total = items.stream().map(OrderItem::getLineTotal).reduce(BigDecimal.ZERO, BigDecimal::add);
		order.update(order.getAddressSnapshot(), order.getDeliveryWindow(), order.getNotes(), total, now);
		orderRepository.save(order);
		itemRepository.saveAll(items);
		record(actor, deviceId, "ORDER_CREATED", order.getId(), Map.of("orderId", order.getId(), "code", order.getCode(), "clientId", order.getClientId(), "total", total.toPlainString()));
		OrderResponse response = toResponse(order, items);
		changeRecorder.record("ORDER", order.getId(), "CREATED", response,
				actor == null ? null : actor.id(), deviceId);
		return response;
	}

	@Transactional(readOnly = true)
	public PageResponse<OrderResponse> list(Pageable pageable) {
		Page<OrderResponse> page = orderRepository.findAll(pageable).map(o -> toResponse(o, itemRepository.findByOrder_Id(o.getId())));
		return PageResponse.from(page);
	}

	@Transactional(readOnly = true)
	public OrderResponse get(UUID id) {
		Order order = findOrder(id);
		return toResponse(order, itemRepository.findByOrder_Id(order.getId()));
	}

	@Transactional
	public OrderResponse changeStatus(UUID id, OrderStatusRequest request, AuthenticatedUser actor, String deviceId) {
		Order order = findOrder(id);
		OrderStatus from = order.getStatus();
		OrderStatus to = request.status();
		if (from == to) {
			throw ApiException.badRequest("SAME_STATUS", "A encomenda já se encontra neste estado.");
		}
		if (!TRANSITIONS.getOrDefault(from, Set.of()).contains(to)) {
			throw ApiException.badRequest("INVALID_STATUS_TRANSITION", "Transição de estado não permitida: " + from + " -> " + to + ".");
		}
		if (to == OrderStatus.CANCELADA && !StringUtils.hasText(request.reason())) {
			throw ApiException.badRequest("REASON_REQUIRED", "Indique o motivo do cancelamento.");
		}
		Instant now = Instant.now();
		order.changeStatus(to, now);
		orderRepository.save(order);
		Map<String, Object> payload = new LinkedHashMap<>();
		payload.put("orderId", order.getId()); payload.put("from", from); payload.put("to", to); payload.put("reason", trim(request.reason()));
		record(actor, deviceId, "ORDER_STATUS_CHANGED", order.getId(), payload);
		OrderResponse response = toResponse(order, itemRepository.findByOrder_Id(order.getId()));
		changeRecorder.record("ORDER", order.getId(), "UPDATED", response,
				actor == null ? null : actor.id(), deviceId);
		return response;
	}

	public Order findOrder(UUID id) {
		return orderRepository.findById(id).orElseThrow(() -> ApiException.notFound("ORDER_NOT_FOUND", "Encomenda não encontrada."));
	}

	private List<OrderItem> buildItems(Order order, List<OrderItemRequest> requests) {
		List<OrderItem> items = new ArrayList<>();
		for (OrderItemRequest req : requests) {
			UUID productId = req.productId();
			String description = req.description().trim();
			BigDecimal unitPrice = req.unitPrice();
			if (productId != null) {
				Product product = productRepository.findById(productId)
						.orElseThrow(() -> ApiException.notFound("PRODUCT_NOT_FOUND", "Produto não encontrado: " + productId));
				if (!product.isActive()) {
					throw ApiException.badRequest("PRODUCT_INACTIVE", "Produto inativo: " + product.getName());
				}
				if (!StringUtils.hasText(description)) description = product.getName();
			}
			BigDecimal lineTotal = unitPrice.multiply(BigDecimal.valueOf(req.quantity()));
			items.add(new OrderItem(UUID.randomUUID(), order, productId, description, req.quantity(), unitPrice, lineTotal));
		}
		return items;
	}

	private OrderResponse toResponse(Order order, List<OrderItem> items) {
		return OrderResponse.from(order, items.stream().map(OrderItemResponse::from).toList());
	}

	private void record(AuthenticatedUser actor, String deviceId, String type, UUID aggregateId, Map<String, Object> payload) {
		eventRecorder.record(type, "ORDER", aggregateId, actor, deviceId, payload);
	}

	private String trim(String v) { return StringUtils.hasText(v) ? v.trim() : null; }
}
