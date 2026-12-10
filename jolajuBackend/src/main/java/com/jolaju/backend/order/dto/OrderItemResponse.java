package com.jolaju.backend.order.dto;
import java.math.BigDecimal;
import java.util.UUID;
import com.jolaju.backend.order.OrderItem;
public record OrderItemResponse(UUID id, UUID productId, String description, int quantity, BigDecimal unitPrice, BigDecimal lineTotal) {
	public static OrderItemResponse from(OrderItem item) { return new OrderItemResponse(item.getId(), item.getProductId(), item.getDescription(), item.getQuantity(), item.getUnitPrice(), item.getLineTotal()); }
}
