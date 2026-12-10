package com.jolaju.backend.product.dto;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;
import com.jolaju.backend.product.Product;
public record ProductResponse(UUID id, String name, String sizeLabel, BigDecimal unitPrice, boolean active, Instant createdAt, Instant updatedAt) {
	public static ProductResponse from(Product p) { return new ProductResponse(p.getId(), p.getName(), p.getSizeLabel(), p.getUnitPrice(), p.isActive(), p.getCreatedAt(), p.getUpdatedAt()); }
}
