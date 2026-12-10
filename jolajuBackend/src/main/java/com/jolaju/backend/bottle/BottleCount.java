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
@Table(name = "bottle_counts")
public class BottleCount {

	@Id
	private UUID id;

	@Enumerated(EnumType.STRING)
	@Column(name = "location_type", nullable = false, length = 20)
	private HolderType locationType;

	@Column(name = "location_id")
	private UUID locationId;

	@Enumerated(EnumType.STRING)
	@Column(nullable = false, length = 20)
	private BottleCountStatus status;

	@Column(length = 500)
	private String notes;

	@Column(name = "created_by")
	private UUID createdBy;

	@Column(name = "created_at", nullable = false)
	private Instant createdAt;

	@Column(name = "closed_at")
	private Instant closedAt;

	@Column(name = "closed_by")
	private UUID closedBy;

	protected BottleCount() {
	}

	public BottleCount(UUID id, HolderType locationType, UUID locationId, String notes, UUID createdBy, Instant now) {
		this.id = id;
		this.locationType = locationType;
		this.locationId = locationId;
		this.status = BottleCountStatus.ABERTA;
		this.notes = notes;
		this.createdBy = createdBy;
		this.createdAt = now;
	}

	public void close(UUID closedBy, Instant now) {
		this.status = BottleCountStatus.FECHADA;
		this.closedBy = closedBy;
		this.closedAt = now;
	}

	public UUID getId() { return id; }
	public HolderType getLocationType() { return locationType; }
	public UUID getLocationId() { return locationId; }
	public BottleCountStatus getStatus() { return status; }
	public String getNotes() { return notes; }
	public UUID getCreatedBy() { return createdBy; }
	public Instant getCreatedAt() { return createdAt; }
	public Instant getClosedAt() { return closedAt; }
	public UUID getClosedBy() { return closedBy; }
}
