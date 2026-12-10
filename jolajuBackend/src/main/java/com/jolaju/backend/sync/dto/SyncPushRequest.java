package com.jolaju.backend.sync.dto;

import java.util.List;

import com.fasterxml.jackson.annotation.JsonProperty;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotEmpty;

public record SyncPushRequest(
		@JsonProperty("device_id") String deviceId,
		@NotEmpty @Valid List<SyncEventEnvelope> events) {
}
