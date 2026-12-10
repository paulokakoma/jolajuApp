package com.jolaju.backend.bottle.dto;

import java.util.UUID;

import com.jolaju.backend.bottle.BottleState;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record StockEntryRequest(
		@NotNull UUID bottleTypeId,
		@NotNull @Min(1) Integer quantity,
		@NotNull BottleState physicalState,
		@Size(max = 300) String reason,
		@Size(max = 500) String notes) {
}
