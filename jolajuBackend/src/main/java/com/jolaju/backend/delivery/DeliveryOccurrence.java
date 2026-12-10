package com.jolaju.backend.delivery;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "delivery_occurrences")
public class DeliveryOccurrence {
	@Id
	private UUID id;
	@Column(name = "delivery_id", nullable = false)
	private UUID deliveryId;
	@Enumerated(EnumType.STRING)
	@Column(nullable = false, length = 40)
	private DeliveryOccurrenceType type;
	@Column(nullable = false, length = 500)
	private String description;
	@Column(name = "reported_by")
	private UUID reportedBy;
	@Column(name = "created_at", nullable = false)
	private Instant createdAt;
	protected DeliveryOccurrence() {}
	public DeliveryOccurrence(UUID id, UUID deliveryId, DeliveryOccurrenceType type, String description, UUID reportedBy, Instant now) {
		this.id = id; this.deliveryId = deliveryId; this.type = type; this.description = description; this.reportedBy = reportedBy; this.createdAt = now;
	}
	public UUID getId() { return id; }
	public UUID getDeliveryId() { return deliveryId; }
	public DeliveryOccurrenceType getType() { return type; }
	public String getDescription() { return description; }
	public UUID getReportedBy() { return reportedBy; }
	public Instant getCreatedAt() { return createdAt; }
}
