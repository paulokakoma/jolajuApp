package com.jolaju.backend.delivery.dto;

import com.jolaju.backend.delivery.DeliveryOccurrenceType;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record DeliveryOccurrenceRequest(@NotNull DeliveryOccurrenceType type,
		@NotBlank @Size(max = 500) String description) {}
