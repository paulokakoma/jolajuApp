package com.jolaju.backend.order.dto;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import com.jolaju.backend.order.Order;
import com.jolaju.backend.order.OrderSource;
import com.jolaju.backend.order.OrderStatus;
public record OrderResponse(UUID id, String code, UUID clientId, OrderStatus status, String addressSnapshot,
		String deliveryWindow, String notes, BigDecimal totalAmount, OrderSource source, UUID createdBy,
		Instant createdAt, Instant updatedAt, List<OrderItemResponse> items) {
	public static OrderResponse from(Order o, List<OrderItemResponse> items) {
		return new OrderResponse(o.getId(), o.getCode(), o.getClientId(), o.getStatus(), o.getAddressSnapshot(), o.getDeliveryWindow(), o.getNotes(), o.getTotalAmount(), o.getSource(), o.getCreatedBy(), o.getCreatedAt(), o.getUpdatedAt(), items);
	}
}
