package com.jolaju.backend.delivery.dto;
import java.time.Instant;
import java.util.UUID;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
public record DeliveryRequest(@NotNull UUID orderId, UUID courierId, Instant scheduledFor, @Size(max=500) String notes) {}
