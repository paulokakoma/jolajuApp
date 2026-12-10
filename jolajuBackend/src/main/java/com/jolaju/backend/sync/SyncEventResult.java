package com.jolaju.backend.sync;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "sync_event_results")
public class SyncEventResult {

	@Id
	@Column(name = "event_id")
	private UUID eventId;

	@Column(name = "device_id", nullable = false, length = 120)
	private String deviceId;

	@Column(name = "actor_id")
	private UUID actorId;

	@Column(name = "event_type", nullable = false, length = 80)
	private String eventType;

	@Column(name = "schema_version", nullable = false)
	private int schemaVersion;

	@Column(nullable = false, length = 20)
	private String status;

	@Column(name = "server_sequence")
	private Long serverSequence;

	@Column(length = 60)
	private String code;

	@Column(length = 500)
	private String message;

	@Column(name = "aggregate_version")
	private Long aggregateVersion;

	@Column(name = "payload_hash", nullable = false, length = 64)
	private String payloadHash;

	@Column(name = "processed_at", nullable = false)
	private Instant processedAt;

	protected SyncEventResult() {
	}

	public SyncEventResult(UUID eventId, String deviceId, UUID actorId, String eventType, int schemaVersion,
			String status, Long serverSequence, String code, String message, Long aggregateVersion,
			String payloadHash, Instant processedAt) {
		this.eventId = eventId;
		this.deviceId = deviceId;
		this.actorId = actorId;
		this.eventType = eventType;
		this.schemaVersion = schemaVersion;
		this.status = status;
		this.serverSequence = serverSequence;
		this.code = code;
		this.message = message;
		this.aggregateVersion = aggregateVersion;
		this.payloadHash = payloadHash;
		this.processedAt = processedAt;
	}

	public UUID getEventId() {
		return eventId;
	}

	public String getDeviceId() {
		return deviceId;
	}

	public UUID getActorId() {
		return actorId;
	}

	public String getEventType() {
		return eventType;
	}

	public int getSchemaVersion() {
		return schemaVersion;
	}

	public String getStatus() {
		return status;
	}

	public Long getServerSequence() {
		return serverSequence;
	}

	public String getCode() {
		return code;
	}

	public String getMessage() {
		return message;
	}

	public Long getAggregateVersion() {
		return aggregateVersion;
	}

	public String getPayloadHash() {
		return payloadHash;
	}

	public Instant getProcessedAt() {
		return processedAt;
	}
}
