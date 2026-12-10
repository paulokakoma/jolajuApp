package com.jolaju.backend.bottle.dto;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import com.jolaju.backend.bottle.BottleCount;
import com.jolaju.backend.bottle.BottleCountStatus;
import com.jolaju.backend.bottle.HolderType;

public record BottleCountResponse(UUID id, HolderType locationType, UUID locationId, BottleCountStatus status,
		String notes, UUID createdBy, Instant createdAt, Instant closedAt, UUID closedBy, List<Item> items) {
	public record Item(UUID bottleTypeId, String bottleTypeName, String physicalState,
			int countedQuantity, int systemQuantity, int differenceQuantity) {
	}
	public static BottleCountResponse from(BottleCount count, List<Item> items) {
		return new BottleCountResponse(count.getId(), count.getLocationType(), count.getLocationId(),
				count.getStatus(), count.getNotes(), count.getCreatedBy(), count.getCreatedAt(),
				count.getClosedAt(), count.getClosedBy(), items);
	}
}
