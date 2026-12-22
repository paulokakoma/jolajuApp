package com.jolaju.backend.delivery;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import jakarta.persistence.Version;

/** Apagar marca deleted_at; a linha deixa de aparecer em todas as consultas. */
@org.hibernate.annotations.SoftDelete(strategy = org.hibernate.annotations.SoftDeleteType.TIMESTAMP, columnName = "deleted_at")
@Entity
@Table(name = "deliveries")
public class Delivery {
	@Id
	private UUID id;
	@Column(nullable = false, unique = true, length = 20)
	private String code;
	@Column(name = "order_id", nullable = false, unique = true)
	private UUID orderId;
	@Column(name = "courier_id")
	private UUID courierId;
	@Enumerated(EnumType.STRING)
	@Column(nullable = false, length = 30)
	private DeliveryStatus status;
	@Column(name = "scheduled_for")
	private Instant scheduledFor;
	@Column(name = "started_at")
	private Instant startedAt;
	@Column(name = "completed_at")
	private Instant completedAt;
	@Column(name = "failure_reason", length = 300)
	private String failureReason;
	@Column(name = "rescheduled_for")
	private Instant rescheduledFor;
	@Column(length = 500)
	private String notes;
	@Column(name = "created_at", nullable = false)
	private Instant createdAt;
	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;
	@Version
	@Column(nullable = false)
	private long version;

	protected Delivery() {}
	public Delivery(UUID id, String code, UUID orderId, UUID courierId, DeliveryStatus status, Instant scheduledFor, String notes, Instant now) {
		this.id = id; this.code = code; this.orderId = orderId; this.courierId = courierId; this.status = status; this.scheduledFor = scheduledFor; this.notes = notes; this.createdAt = now; this.updatedAt = now;
	}
	/** Nova data marcada pela gestão (sem mudar o estado). */
	public void schedule(Instant when, Instant now) { this.scheduledFor = when; this.rescheduledFor = null; this.updatedAt = now; }
	public void assignCourier(UUID courierId, Instant now) { this.courierId = courierId; this.updatedAt = now; }
	public void start(Instant now) { this.status = DeliveryStatus.EM_ROTA; this.startedAt = now; this.updatedAt = now; }
	public void complete(DeliveryStatus status, Instant now) { this.status = status; this.completedAt = now; this.updatedAt = now; }
	public void fail(String reason, Instant now) { this.status = DeliveryStatus.FALHADA; this.failureReason = reason; this.completedAt = now; this.updatedAt = now; }
	public void reschedule(Instant when, String reason, Instant now) { this.status = DeliveryStatus.REMARCADA; this.rescheduledFor = when; this.failureReason = reason; this.updatedAt = now; }
	public void cancel(String reason, Instant now) { this.status = DeliveryStatus.CANCELADA; this.failureReason = reason; this.updatedAt = now; }
	public void reopenPending(Instant when, Instant now) { this.status = DeliveryStatus.PENDENTE; this.scheduledFor = when; this.rescheduledFor = null; this.failureReason = null; this.completedAt = null; this.updatedAt = now; }
	public UUID getId() { return id; }
	public String getCode() { return code; }
	public UUID getOrderId() { return orderId; }
	public UUID getCourierId() { return courierId; }
	public DeliveryStatus getStatus() { return status; }
	public Instant getScheduledFor() { return scheduledFor; }
	public Instant getStartedAt() { return startedAt; }
	public Instant getCompletedAt() { return completedAt; }
	public String getFailureReason() { return failureReason; }
	public Instant getRescheduledFor() { return rescheduledFor; }
	public String getNotes() { return notes; }
	/** Junta as notas do entregador (observações, garrafões) às da entrega. */
	public void addNotes(String extra) {
		if (extra == null || extra.isBlank()) return;
		String text = notes == null || notes.isBlank() ? extra.trim() : notes + " · " + extra.trim();
		this.notes = text.length() > 500 ? text.substring(0, 500) : text;
	}
	public Instant getCreatedAt() { return createdAt; }
	public Instant getUpdatedAt() { return updatedAt; }
}
