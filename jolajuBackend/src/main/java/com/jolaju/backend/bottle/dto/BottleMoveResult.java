package com.jolaju.backend.bottle.dto;

import java.util.List;
import java.util.UUID;

public record BottleMoveResult(UUID eventId, UUID correlationId, List<BottleMovementResponse> movements) {
}
