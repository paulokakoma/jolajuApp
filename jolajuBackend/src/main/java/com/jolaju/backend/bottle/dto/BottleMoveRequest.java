package com.jolaju.backend.bottle.dto;

import java.util.List;
import java.util.UUID;

import com.jolaju.backend.bottle.BottleMovementType;
import com.jolaju.backend.bottle.BottleState;
import com.jolaju.backend.bottle.HolderType;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record BottleMoveRequest(
		@NotEmpty List<UUID> bottleIds,
		@NotNull BottleMovementType movementType,
		@NotNull BottleState toState,
		@NotNull HolderType toHolderType,
		UUID toHolderId,
		UUID correlationId,
		@Size(max = 300) String reason,
		@Size(max = 500) String notes) {
}
