package com.jolaju.backend.delivery.dto;
import java.util.UUID;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
public record DeliveredItemRequest(@NotNull UUID deliveryItemId, @NotNull @Min(0) Integer quantityDelivered) {}
