package com.jolaju.backend.alert;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.*;

@Entity
@Table(name = "alerts")
public class Alert {

	public enum Type { CONTA_A_VENCER, CONTA_VENCIDA }

	public enum Status {
		/** Visível e por tratar. */
		ATIVO,
		/** Visto pelo gestor; continua visível até ser pago. */
		LIDO,
		/** Silenciado com justificação; deixa de destacar. */
		SILENCIADO,
		/** A conta foi paga ou cancelada. */
		RESOLVIDO
	}

	@Id private UUID id;
	@Enumerated(EnumType.STRING) @Column(name = "alert_type", nullable = false, length = 30) private Type type;
	@Column(name = "occurrence_id", nullable = false) private UUID occurrenceId;
	@Column(name = "payable_id", nullable = false) private UUID payableId;
	@Column(nullable = false, length = 160) private String title;
	@Column(nullable = false, length = 400) private String message;
	@Column(nullable = false) private short priority;
	@Enumerated(EnumType.STRING) @Column(nullable = false, length = 20) private Status status;
	@Column(name = "silenced_reason", length = 300) private String silencedReason;
	@Column(name = "read_at") private Instant readAt;
	@Column(name = "resolved_at") private Instant resolvedAt;
	@Column(name = "created_at", nullable = false) private Instant createdAt;
	@Column(name = "updated_at", nullable = false) private Instant updatedAt;

	protected Alert() {}

	public Alert(UUID id, Type type, UUID occurrenceId, UUID payableId, String title, String message,
			int priority, Instant now) {
		this.id = id; this.type = type; this.occurrenceId = occurrenceId; this.payableId = payableId;
		this.title = title; this.message = message; this.priority = (short) priority;
		this.status = Status.ATIVO; this.createdAt = now; this.updatedAt = now;
	}

	public void refresh(String title, String message, Instant now) {
		this.title = title; this.message = message; this.updatedAt = now;
	}
	public void markRead(Instant now) {
		if (status == Status.ATIVO) { status = Status.LIDO; readAt = now; updatedAt = now; }
	}
	public void silence(String reason, Instant now) {
		status = Status.SILENCIADO; silencedReason = reason; updatedAt = now;
	}
	/** Conta vencida e ainda por pagar: o alerta lido volta a destacar-se. */
	public void remind(Instant now) {
		if (status == Status.LIDO) { status = Status.ATIVO; updatedAt = now; }
	}
	public void resolve(Instant now) {
		status = Status.RESOLVIDO; resolvedAt = now; updatedAt = now;
	}

	public UUID getId() { return id; } public Type getType() { return type; }
	public UUID getOccurrenceId() { return occurrenceId; } public UUID getPayableId() { return payableId; }
	public String getTitle() { return title; } public String getMessage() { return message; }
	public int getPriority() { return priority; } public Status getStatus() { return status; }
	public String getSilencedReason() { return silencedReason; } public Instant getReadAt() { return readAt; }
	public Instant getResolvedAt() { return resolvedAt; } public Instant getCreatedAt() { return createdAt; }
	public Instant getUpdatedAt() { return updatedAt; }
}
