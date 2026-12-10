package com.jolaju.backend.sync.dto;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import com.fasterxml.jackson.annotation.JsonProperty;

public record SyncEventEnvelope(
		@JsonProperty("event_id") UUID eventId,
		@JsonProperty("idempotency_key") String idempotencyKey,
		@JsonProperty("event_type") String eventType,
		@JsonProperty("schema_version") Integer schemaVersion,
		@JsonProperty("occurred_at") Instant occurredAt,
		@JsonProperty("local_sequence") Long localSequence,
		@JsonProperty("actor_id") String actorId,
		@JsonProperty("actor_role") String actorRole,
		@JsonProperty("device_id") String deviceId,
		@JsonProperty("app_version") String appVersion,
		@JsonProperty("aggregate_type") String aggregateType,
		@JsonProperty("aggregate_id") UUID aggregateId,
		@JsonProperty("correlation_id") UUID correlationId,
		@JsonProperty("causation_id") UUID causationId,
		@JsonProperty("payload") Map<String, Object> payload) {
}
