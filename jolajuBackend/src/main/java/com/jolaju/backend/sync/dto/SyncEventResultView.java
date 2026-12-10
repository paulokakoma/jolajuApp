package com.jolaju.backend.sync.dto;

import java.util.UUID;

import com.fasterxml.jackson.annotation.JsonProperty;

public record SyncEventResultView(
		@JsonProperty("event_id") UUID eventId,
		String status,
		@JsonProperty("server_sequence") Long serverSequence,
		String code,
		String message,
		@JsonProperty("aggregate_version") Long aggregateVersion) {
}
