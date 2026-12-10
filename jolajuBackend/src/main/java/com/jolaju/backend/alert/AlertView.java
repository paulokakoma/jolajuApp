package com.jolaju.backend.alert;

import java.time.Instant;
import java.util.UUID;

public record AlertView(UUID id, Alert.Type type, UUID occurrenceId, UUID payableId, String title,
		String message, int priority, Alert.Status status, String silencedReason, Instant readAt,
		Instant createdAt, Instant updatedAt) {

	public static AlertView from(Alert a) {
		return new AlertView(a.getId(), a.getType(), a.getOccurrenceId(), a.getPayableId(), a.getTitle(),
				a.getMessage(), a.getPriority(), a.getStatus(), a.getSilencedReason(), a.getReadAt(),
				a.getCreatedAt(), a.getUpdatedAt());
	}
}
