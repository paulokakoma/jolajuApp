package com.jolaju.backend.bottle.dto;

import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record BottleTypeRequest(
		@NotBlank @Size(max = 80) String name,
		@NotNull @Min(1) Integer capacityLiters,
		Boolean active) {
}
