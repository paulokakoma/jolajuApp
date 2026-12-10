package com.jolaju.backend.bottle.dto;

import java.time.Instant;
import java.util.UUID;

import com.jolaju.backend.bottle.BottleType;

public record BottleTypeResponse(UUID id, String name, int capacityLiters, boolean active,
		Instant createdAt, Instant updatedAt) {
	public static BottleTypeResponse from(BottleType type) {
		return new BottleTypeResponse(type.getId(), type.getName(), type.getCapacityLiters(), type.isActive(),
				type.getCreatedAt(), type.getUpdatedAt());
	}
}
