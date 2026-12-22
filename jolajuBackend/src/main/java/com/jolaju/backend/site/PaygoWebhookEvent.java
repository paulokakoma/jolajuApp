package com.jolaju.backend.site;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/** Aviso recebido da PayGo, guardado tal como chegou. */
@Entity
@Table(name = "paygo_webhook_events")
public class PaygoWebhookEvent {

	@Id
	private UUID id;
	@Column(name = "signature_valid", nullable = false)
	private boolean signatureValid;
	@Column(name = "payment_id", length = 60)
	private String paymentId;
	@Column(nullable = false, length = 10000)
	private String body;
	@Column(name = "received_at", nullable = false)
	private Instant receivedAt;

	protected PaygoWebhookEvent() {
	}

	PaygoWebhookEvent(UUID id, boolean signatureValid, String paymentId, String body, Instant receivedAt) {
		this.id = id;
		this.signatureValid = signatureValid;
		this.paymentId = paymentId;
		this.body = body.length() > 10000 ? body.substring(0, 10000) : body;
		this.receivedAt = receivedAt;
	}
}
