package com.jolaju.backend.order.dto;
import java.util.List;
import java.util.UUID;
import com.jolaju.backend.order.OrderSource;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
public record OrderRequest(@NotNull UUID clientId, @NotBlank @Size(max=300) String addressSnapshot,
		@Size(max=120) String deliveryWindow, @Size(max=500) String notes, OrderSource source,
		@NotEmpty @Valid List<OrderItemRequest> items) {}
