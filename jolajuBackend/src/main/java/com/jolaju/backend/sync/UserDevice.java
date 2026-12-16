package com.jolaju.backend.sync;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import jakarta.persistence.Version;

@Entity
@Table(name = "user_devices")
public class UserDevice {

	@Id
	private UUID id;

	@Column(name = "user_id", nullable = false)
	private UUID userId;

	@Column(name = "device_id", nullable = false, unique = true, length = 120)
	private String deviceId;

	@Column(length = 40)
	private String platform;

	@Column(name = "app_version", length = 40)
	private String appVersion;

	@Column(nullable = false)
	private boolean active;

	@Column(name = "first_seen_at", nullable = false)
	private Instant firstSeenAt;

	@Column(name = "last_seen_at", nullable = false)
	private Instant lastSeenAt;

	@Version
	@Column(nullable = false)
	private long version;

	protected UserDevice() {
	}

	public UserDevice(UUID id, UUID userId, String deviceId, String platform, String appVersion, Instant now) {
		this.id = id;
		this.userId = userId;
		this.deviceId = deviceId;
		this.platform = platform;
		this.appVersion = appVersion;
		this.active = true;
		this.firstSeenAt = now;
		this.lastSeenAt = now;
	}

	public UUID getId() {
		return id;
	}

	public UUID getUserId() {
		return userId;
	}

	public String getDeviceId() {
		return deviceId;
	}

	public boolean isActive() {
		return active;
	}

	/** O aparelho passa a ser usado por outro utilizador (gestão partilhada). */
	public void rebind(UUID newUserId, Instant now) {
		this.userId = newUserId;
		this.lastSeenAt = now;
	}

	public void touch(String appVersion, Instant now) {
		this.lastSeenAt = now;
		if (appVersion != null && !appVersion.isBlank()) {
			this.appVersion = appVersion.trim();
		}
	}
}
