package com.jolaju.backend.bottle.dto;

import java.util.UUID;

import com.jolaju.backend.bottle.HolderType;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record CollectUnidentifiedRequest(
		@NotNull UUID bottleTypeId,
		@NotNull HolderType fromHolderType,
		UUID fromHolderId,
		@NotNull HolderType toHolderType,
		UUID toHolderId,
		UUID correlationId,
		@Size(max = 500) String notes) {
}
