package com.jolaju.backend.delivery.dto;
import java.math.BigDecimal;
import java.util.List;
import java.util.UUID;
import jakarta.validation.Valid;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Size;
public record DeliveryCompleteRequest(@Valid List<DeliveredItemRequest> items, List<UUID> deliveredBottleIds, List<UUID> collectedEmptyBottleIds,
		@Size(max=500) String notes, @DecimalMin("0.01") BigDecimal paymentAmount, String paymentMethod, @Size(max=120) String paymentReference) {}
