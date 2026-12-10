package com.jolaju.backend.delivery.dto;
import java.time.Instant;
import java.util.UUID;
import com.jolaju.backend.delivery.DeliveryOccurrence;
public record DeliveryOccurrenceResponse(UUID id, String type, String description, UUID reportedBy, Instant createdAt) {
	public static DeliveryOccurrenceResponse from(DeliveryOccurrence o) { return new DeliveryOccurrenceResponse(o.getId(), o.getType().name(), o.getDescription(), o.getReportedBy(), o.getCreatedAt()); }
}
