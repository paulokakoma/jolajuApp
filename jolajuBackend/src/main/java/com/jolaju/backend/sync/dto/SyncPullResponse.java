package com.jolaju.backend.sync.dto;

import java.time.Instant;
import java.util.List;

import com.fasterxml.jackson.annotation.JsonProperty;

public record SyncPullResponse(
		List<SyncChangeView> changes,
		String cursor,
		@JsonProperty("has_more") boolean hasMore,
		@JsonProperty("server_time") Instant serverTime) {
}
