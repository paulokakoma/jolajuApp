package com.jolaju.backend.order.dto;
import java.math.BigDecimal;
import java.util.UUID;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
public record OrderItemRequest(UUID productId, @NotBlank @Size(max=160) String description,
		@NotNull @Min(1) Integer quantity, @NotNull @DecimalMin("0.01") BigDecimal unitPrice) {}
