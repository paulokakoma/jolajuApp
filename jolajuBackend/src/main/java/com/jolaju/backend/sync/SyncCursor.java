package com.jolaju.backend.sync;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "sync_cursors")
public class SyncCursor {

	@Id
	@Column(name = "device_id", length = 120)
	private String deviceId;

	@Column(name = "user_id", nullable = false)
	private UUID userId;

	@Column(name = "last_pulled_server_sequence", nullable = false)
	private long lastPulledServerSequence;

	@Column(name = "last_push_at")
	private Instant lastPushAt;

	@Column(name = "last_pull_at")
	private Instant lastPullAt;

	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	protected SyncCursor() {
	}

	public SyncCursor(String deviceId, UUID userId, long lastPulledServerSequence, Instant now) {
		this.deviceId = deviceId;
		this.userId = userId;
		this.lastPulledServerSequence = lastPulledServerSequence;
		this.updatedAt = now;
	}

	public String getDeviceId() {
		return deviceId;
	}

	public UUID getUserId() {
		return userId;
	}

	public long getLastPulledServerSequence() {
		return lastPulledServerSequence;
	}

	public void pulledTo(long sequence, Instant now) {
		this.lastPulledServerSequence = sequence;
		this.lastPullAt = now;
		this.updatedAt = now;
	}

	public void pushedAt(Instant now) {
		this.lastPushAt = now;
		this.updatedAt = now;
	}
}
