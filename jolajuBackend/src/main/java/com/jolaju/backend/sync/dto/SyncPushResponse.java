package com.jolaju.backend.sync.dto;

import java.time.Instant;
import java.util.List;

import com.fasterxml.jackson.annotation.JsonProperty;

public record SyncPushResponse(
		@JsonProperty("server_received_at") Instant serverReceivedAt,
		List<SyncEventResultView> results) {
}
