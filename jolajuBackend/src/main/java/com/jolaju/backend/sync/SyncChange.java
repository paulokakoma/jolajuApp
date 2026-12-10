package com.jolaju.backend.sync;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "sync_changes")
public class SyncChange {

	@Id
	@GeneratedValue(strategy = GenerationType.IDENTITY)
	@Column(name = "server_sequence")
	private Long serverSequence;

	@Column(name = "entity_type", nullable = false, length = 40)
	private String entityType;

	@Column(name = "entity_id", nullable = false)
	private UUID entityId;

	@Column(nullable = false, length = 20)
	private String operation;

	@Column(name = "aggregate_version")
	private Long aggregateVersion;

	@Column(nullable = false, columnDefinition = "text")
	private String payload;

	@Column(name = "occurred_at", nullable = false)
	private Instant occurredAt;

	@Column(name = "actor_id")
	private UUID actorId;

	@Column(name = "device_id", length = 120)
	private String deviceId;

	protected SyncChange() {
	}

	public SyncChange(String entityType, UUID entityId, String operation, Long aggregateVersion,
			String payload, Instant occurredAt, UUID actorId, String deviceId) {
		this.entityType = entityType;
		this.entityId = entityId;
		this.operation = operation;
		this.aggregateVersion = aggregateVersion;
		this.payload = payload;
		this.occurredAt = occurredAt;
		this.actorId = actorId;
		this.deviceId = deviceId;
	}

	public Long getServerSequence() {
		return serverSequence;
	}

	public String getEntityType() {
		return entityType;
	}

	public UUID getEntityId() {
		return entityId;
	}

	public String getOperation() {
		return operation;
	}

	public Long getAggregateVersion() {
		return aggregateVersion;
	}

	public String getPayload() {
		return payload;
	}

	public Instant getOccurredAt() {
		return occurredAt;
	}

	public UUID getActorId() {
		return actorId;
	}

	public String getDeviceId() {
		return deviceId;
	}
}
