package com.jolaju.backend.bottle.dto;

import java.time.Instant;
import java.util.UUID;

import com.jolaju.backend.bottle.Bottle;
import com.jolaju.backend.bottle.BottleCondition;
import com.jolaju.backend.bottle.BottleState;
import com.jolaju.backend.bottle.HolderType;

public record BottleResponse(UUID id, String code, UUID bottleTypeId, String bottleTypeName,
		int capacityLiters, BottleState physicalState, HolderType holderType, UUID holderId,
		BottleCondition condition, boolean active, boolean provisional, Instant createdAt, Instant updatedAt,
		UUID lastClientId, String lastClientName, Instant lastReturnedAt) {
	public static BottleResponse from(Bottle bottle) {
		return new BottleResponse(bottle.getId(), bottle.getCode(), bottle.getBottleType().getId(),
				bottle.getBottleType().getName(), bottle.getBottleType().getCapacityLiters(),
				bottle.getPhysicalState(), bottle.getHolderType(), bottle.getHolderId(),
				bottle.getCondition(), bottle.isActive(), bottle.isProvisional(),
				bottle.getCreatedAt(), bottle.getUpdatedAt(),
				bottle.getLastClientId(), bottle.getLastClientName(), bottle.getLastReturnedAt());
	}
}
