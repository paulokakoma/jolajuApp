package com.jolaju.backend.delivery.dto;
import java.util.UUID;
import com.jolaju.backend.delivery.DeliveryItem;
public record DeliveryItemResponse(UUID id, UUID orderItemId, UUID productId, String description, int quantityOrdered, int quantityDelivered) {
	public static DeliveryItemResponse from(DeliveryItem i) { return new DeliveryItemResponse(i.getId(), i.getOrderItemId(), i.getProductId(), i.getDescription(), i.getQuantityOrdered(), i.getQuantityDelivered()); }
}
