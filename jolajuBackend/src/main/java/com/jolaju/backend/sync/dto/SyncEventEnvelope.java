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
		@JsonProperty("aggregate_id") String aggregateIdText,
		@JsonProperty("correlation_id") String correlationIdText,
		@JsonProperty("causation_id") String causationIdText,
		@JsonProperty("payload") Map<String, Object> payload) {

	// Os ids opcionais chegam como texto: um valor que não seja UUID (ex.: dados
	// de demonstração) fica nulo e o evento é recusado sozinho, sem tornar
	// inválido o lote inteiro.

	public UUID aggregateId() {
		return uuid(aggregateIdText);
	}

	public UUID correlationId() {
		return uuid(correlationIdText);
	}

	public UUID causationId() {
		return uuid(causationIdText);
	}

	private static UUID uuid(String value) {
		if (value == null || value.isBlank()) {
			return null;
		}
		try {
			return UUID.fromString(value.trim());
		}
		catch (IllegalArgumentException exception) {
			return null;
		}
	}
}
