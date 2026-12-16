package com.jolaju.backend.sms;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/** SMS a um cliente. Estados: PENDENTE → ENVIADA, ou FALHADA. */
@Entity
@Table(name = "sms_messages")
public class SmsMessage {

	public static final String PENDENTE = "PENDENTE";
	public static final String ENVIADA = "ENVIADA";
	public static final String FALHADA = "FALHADA";

	@Id
	private UUID id;
	@Column(name = "client_id")
	private UUID clientId;
	@Column(nullable = false, length = 20)
	private String phone;
	@Column(nullable = false, length = 640)
	private String text;
	@Column(nullable = false, length = 20)
	private String status;
	@Column(name = "provider_id", length = 60)
	private String providerId;
	@Column(length = 300)
	private String error;
	@Column(nullable = false)
	private int attempts;
	@Column(name = "created_by")
	private UUID createdBy;
	@Column(name = "created_at", nullable = false)
	private Instant createdAt;
	@Column(name = "sent_at")
	private Instant sentAt;
	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	protected SmsMessage() {
	}

	public SmsMessage(UUID id, UUID clientId, String phone, String text, UUID createdBy, Instant now) {
		this.id = id;
		this.clientId = clientId;
		this.phone = phone;
		this.text = text;
		this.status = PENDENTE;
		this.createdBy = createdBy;
		this.createdAt = now;
		this.updatedAt = now;
	}

	void sent(String providerId, Instant now) {
		this.status = ENVIADA;
		this.providerId = providerId;
		this.error = null;
		this.attempts++;
		this.sentAt = now;
		this.updatedAt = now;
	}

	/** A MIMO não respondeu: fica pendente, sem gastar tentativas. */
	void waiting(String error, Instant now) {
		this.error = error == null ? null : error.substring(0, Math.min(error.length(), 300));
		this.updatedAt = now;
	}

	void failed(String error, boolean finalFailure, Instant now) {
		this.attempts++;
		this.error = error == null ? null : error.substring(0, Math.min(error.length(), 300));
		if (finalFailure) {
			this.status = FALHADA;
		}
		this.updatedAt = now;
	}

	public UUID getId() { return id; }
	public UUID getClientId() { return clientId; }
	public String getPhone() { return phone; }
	public String getText() { return text; }
	public String getStatus() { return status; }
	public String getProviderId() { return providerId; }
	public String getError() { return error; }
	public int getAttempts() { return attempts; }
	public Instant getCreatedAt() { return createdAt; }
	public Instant getSentAt() { return sentAt; }
	public Instant getUpdatedAt() { return updatedAt; }
}
