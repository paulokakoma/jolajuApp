package com.jolaju.backend.bottle.dto;

import java.util.List;
import java.util.UUID;

import com.jolaju.backend.bottle.BottleState;
import com.jolaju.backend.bottle.HolderType;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record BottleCountRequest(
		@NotNull HolderType locationType,
		UUID locationId,
		@Size(max = 500) String notes,
		@NotEmpty @Valid List<Item> items) {

	public record Item(
			@NotNull UUID bottleTypeId,
			@NotNull BottleState physicalState,
			@NotNull @Min(0) Integer countedQuantity) {
	}
}
