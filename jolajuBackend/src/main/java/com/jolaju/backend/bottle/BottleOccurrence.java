package com.jolaju.backend.bottle;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "bottle_occurrences")
public class BottleOccurrence {

	@Id
	private UUID id;

	@Column(name = "bottle_id")
	private UUID bottleId;

	@Enumerated(EnumType.STRING)
	@Column(nullable = false, length = 40)
	private BottleOccurrenceType type;

	@Enumerated(EnumType.STRING)
	@Column(nullable = false, length = 20)
	private BottleOccurrenceStatus status;

	@Column(nullable = false, length = 500)
	private String description;

	@Column(name = "reported_by")
	private UUID reportedBy;

	@Column(name = "resolved_by")
	private UUID resolvedBy;

	@Column(name = "resolution_notes", length = 500)
	private String resolutionNotes;

	@Column(name = "created_at", nullable = false)
	private Instant createdAt;

	@Column(name = "resolved_at")
	private Instant resolvedAt;

	protected BottleOccurrence() {
	}

	public BottleOccurrence(UUID id, UUID bottleId, BottleOccurrenceType type, String description,
			UUID reportedBy, Instant now) {
		this.id = id;
		this.bottleId = bottleId;
		this.type = type;
		this.status = BottleOccurrenceStatus.ABERTA;
		this.description = description;
		this.reportedBy = reportedBy;
		this.createdAt = now;
	}

	public void resolve(UUID resolvedBy, String notes, Instant now) {
		this.status = BottleOccurrenceStatus.RESOLVIDA;
		this.resolvedBy = resolvedBy;
		this.resolutionNotes = notes;
		this.resolvedAt = now;
	}

	public UUID getId() { return id; }
	public UUID getBottleId() { return bottleId; }
	public BottleOccurrenceType getType() { return type; }
	public BottleOccurrenceStatus getStatus() { return status; }
	public String getDescription() { return description; }
	public UUID getReportedBy() { return reportedBy; }
	public UUID getResolvedBy() { return resolvedBy; }
	public String getResolutionNotes() { return resolutionNotes; }
	public Instant getCreatedAt() { return createdAt; }
	public Instant getResolvedAt() { return resolvedAt; }
}
