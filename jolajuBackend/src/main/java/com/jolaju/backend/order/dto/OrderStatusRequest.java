package com.jolaju.backend.order.dto;
import com.jolaju.backend.order.OrderStatus;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
public record OrderStatusRequest(@NotNull OrderStatus status, @Size(max=300) String reason) {}
