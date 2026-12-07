package com.jolaju.backend.event;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

import org.hibernate.annotations.Immutable;

@Entity
@Table(name = "operational_events")
@Immutable
public class OperationalEvent {

	@Id
	private UUID id;

	@Column(name = "event_type", nullable = false, length = 80)
	private String eventType;

	@Column(name = "schema_version", nullable = false)
	private int schemaVersion;

	@Column(name = "aggregate_type", nullable = false, length = 40)
	private String aggregateType;

	@Column(name = "aggregate_id", nullable = false)
	private UUID aggregateId;

	@Column(name = "actor_id")
	private UUID actorId;

	@Column(name = "actor_role", length = 40)
	private String actorRole;

	@Column(name = "device_id", length = 120)
	private String deviceId;

	@Column(name = "app_version", length = 40)
	private String appVersion;

	@Column(name = "occurred_at", nullable = false)
	private Instant occurredAt;

	@Column(name = "received_at", nullable = false)
	private Instant receivedAt;

	@Column(name = "correlation_id")
	private UUID correlationId;

	@Column(name = "causation_id")
	private UUID causationId;

	@Column(name = "idempotency_key", nullable = false, unique = true, length = 120)
	private String idempotencyKey;

	@Column(name = "payload", nullable = false, columnDefinition = "text")
	private String payload;

	protected OperationalEvent() {
	}

	public OperationalEvent(UUID id, String eventType, int schemaVersion, String aggregateType,
			UUID aggregateId, UUID actorId, String actorRole, String deviceId, String appVersion,
			Instant occurredAt, Instant receivedAt, UUID correlationId, UUID causationId,
			String idempotencyKey, String payload) {
		this.id = id;
		this.eventType = eventType;
		this.schemaVersion = schemaVersion;
		this.aggregateType = aggregateType;
		this.aggregateId = aggregateId;
		this.actorId = actorId;
		this.actorRole = actorRole;
		this.deviceId = deviceId;
		this.appVersion = appVersion;
		this.occurredAt = occurredAt;
		this.receivedAt = receivedAt;
		this.correlationId = correlationId;
		this.causationId = causationId;
		this.idempotencyKey = idempotencyKey;
		this.payload = payload;
	}

	public UUID getId() {
		return id;
	}

	public String getEventType() {
		return eventType;
	}

	public String getAggregateType() {
		return aggregateType;
	}

	public UUID getAggregateId() {
		return aggregateId;
	}

	public Instant getOccurredAt() {
		return occurredAt;
	}

	public Instant getReceivedAt() {
		return receivedAt;
	}

	public String getPayload() {
		return payload;
	}

}
