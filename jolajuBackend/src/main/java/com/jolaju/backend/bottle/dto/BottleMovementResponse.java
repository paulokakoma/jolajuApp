package com.jolaju.backend.bottle.dto;

import java.time.Instant;
import java.util.UUID;

import com.jolaju.backend.bottle.BottleMovement;
import com.jolaju.backend.bottle.BottleMovementType;
import com.jolaju.backend.bottle.BottleState;
import com.jolaju.backend.bottle.HolderType;

public record BottleMovementResponse(UUID id, UUID bottleId, String bottleCode, UUID eventId,
		BottleMovementType movementType, BottleState fromState, HolderType fromHolderType, UUID fromHolderId,
		BottleState toState, HolderType toHolderType, UUID toHolderId, UUID actorId, String reason,
		String notes, Instant occurredAt, Instant receivedAt, UUID correlationId, UUID reversedByMovementId) {
	public static BottleMovementResponse from(BottleMovement movement) {
		return new BottleMovementResponse(movement.getId(), movement.getBottle().getId(), movement.getBottle().getCode(),
				movement.getEventId(), movement.getMovementType(), movement.getFromState(), movement.getFromHolderType(),
				movement.getFromHolderId(), movement.getToState(), movement.getToHolderType(), movement.getToHolderId(),
				movement.getActorId(), movement.getReason(), movement.getNotes(), movement.getOccurredAt(),
				movement.getReceivedAt(), movement.getCorrelationId(), movement.getReversedByMovementId());
	}
}
