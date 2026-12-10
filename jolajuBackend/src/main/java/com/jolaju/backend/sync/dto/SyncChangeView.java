package com.jolaju.backend.sync.dto;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import com.fasterxml.jackson.annotation.JsonProperty;

public record SyncChangeView(
		@JsonProperty("server_sequence") Long serverSequence,
		@JsonProperty("entity_type") String entityType,
		@JsonProperty("entity_id") UUID entityId,
		String operation,
		@JsonProperty("aggregate_version") Long aggregateVersion,
		Map<String, Object> data,
		@JsonProperty("occurred_at") Instant occurredAt) {
}
