package com.jolaju.backend.bottle.dto;

import java.time.Instant;
import java.util.UUID;

import com.jolaju.backend.bottle.BottleOccurrence;
import com.jolaju.backend.bottle.BottleOccurrenceStatus;
import com.jolaju.backend.bottle.BottleOccurrenceType;

public record BottleOccurrenceResponse(UUID id, UUID bottleId, BottleOccurrenceType type,
		BottleOccurrenceStatus status, String description, UUID reportedBy, UUID resolvedBy,
		String resolutionNotes, Instant createdAt, Instant resolvedAt) {
	public static BottleOccurrenceResponse from(BottleOccurrence occurrence) {
		return new BottleOccurrenceResponse(occurrence.getId(), occurrence.getBottleId(), occurrence.getType(),
				occurrence.getStatus(), occurrence.getDescription(), occurrence.getReportedBy(),
				occurrence.getResolvedBy(), occurrence.getResolutionNotes(), occurrence.getCreatedAt(),
				occurrence.getResolvedAt());
	}
}
