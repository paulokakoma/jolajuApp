package com.jolaju.backend.bottle;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.FetchType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;

import org.hibernate.annotations.Immutable;

@Entity
@Table(name = "bottle_movements")
@Immutable
public class BottleMovement {

	@Id
	private UUID id;

	@ManyToOne(fetch = FetchType.LAZY, optional = false)
	@JoinColumn(name = "bottle_id", nullable = false)
	private Bottle bottle;

	@Column(name = "event_id", nullable = false)
	private UUID eventId;

	@Enumerated(EnumType.STRING)
	@Column(name = "movement_type", nullable = false, length = 50)
	private BottleMovementType movementType;

	@Enumerated(EnumType.STRING)
	@Column(name = "from_state", nullable = false, length = 20)
	private BottleState fromState;

	@Enumerated(EnumType.STRING)
	@Column(name = "from_holder_type", nullable = false, length = 20)
	private HolderType fromHolderType;

	@Column(name = "from_holder_id")
	private UUID fromHolderId;

	@Enumerated(EnumType.STRING)
	@Column(name = "to_state", nullable = false, length = 20)
	private BottleState toState;

	@Enumerated(EnumType.STRING)
	@Column(name = "to_holder_type", nullable = false, length = 20)
	private HolderType toHolderType;

	@Column(name = "to_holder_id")
	private UUID toHolderId;

	@Column(name = "actor_id")
	private UUID actorId;

	@Column(name = "actor_role", length = 40)
	private String actorRole;

	@Column(name = "device_id", length = 120)
	private String deviceId;

	@Column(length = 300)
	private String reason;

	@Column(length = 500)
	private String notes;

	@Column(name = "occurred_at", nullable = false)
	private Instant occurredAt;

	@Column(name = "received_at", nullable = false)
	private Instant receivedAt;

	@Column(name = "correlation_id")
	private UUID correlationId;

	@Column(name = "reversed_by_movement_id")
	private UUID reversedByMovementId;

	@Column(name = "created_at", nullable = false)
	private Instant createdAt;

	protected BottleMovement() {
	}

	public BottleMovement(UUID id, Bottle bottle, UUID eventId, BottleMovementType movementType,
			BottleState fromState, HolderType fromHolderType, UUID fromHolderId,
			BottleState toState, HolderType toHolderType, UUID toHolderId,
			UUID actorId, String actorRole, String deviceId, String reason, String notes,
			Instant occurredAt, Instant receivedAt, UUID correlationId) {
		this.id = id;
		this.bottle = bottle;
		this.eventId = eventId;
		this.movementType = movementType;
		this.fromState = fromState;
		this.fromHolderType = fromHolderType;
		this.fromHolderId = fromHolderId;
		this.toState = toState;
		this.toHolderType = toHolderType;
		this.toHolderId = toHolderId;
		this.actorId = actorId;
		this.actorRole = actorRole;
		this.deviceId = deviceId;
		this.reason = reason;
		this.notes = notes;
		this.occurredAt = occurredAt;
		this.receivedAt = receivedAt;
		this.correlationId = correlationId;
		this.createdAt = receivedAt;
	}

	public UUID getId() { return id; }
	public Bottle getBottle() { return bottle; }
	public UUID getEventId() { return eventId; }
	public BottleMovementType getMovementType() { return movementType; }
	public BottleState getFromState() { return fromState; }
	public HolderType getFromHolderType() { return fromHolderType; }
	public UUID getFromHolderId() { return fromHolderId; }
	public BottleState getToState() { return toState; }
	public HolderType getToHolderType() { return toHolderType; }
	public UUID getToHolderId() { return toHolderId; }
	public UUID getActorId() { return actorId; }
	public String getActorRole() { return actorRole; }
	public String getDeviceId() { return deviceId; }
	public String getReason() { return reason; }
	public String getNotes() { return notes; }
	public Instant getOccurredAt() { return occurredAt; }
	public Instant getReceivedAt() { return receivedAt; }
	public UUID getCorrelationId() { return correlationId; }
	public UUID getReversedByMovementId() { return reversedByMovementId; }
}
