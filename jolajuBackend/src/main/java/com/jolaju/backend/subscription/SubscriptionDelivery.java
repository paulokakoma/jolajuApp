package com.jolaju.backend.subscription;

import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/** Entrega gerada por uma subscrição (do plano, grátis ou extra). */
@Entity
@Table(name = "subscription_deliveries")
public class SubscriptionDelivery {
	public static final String PLANO = "PLANO";
	public static final String GRATIS = "GRATIS";
	public static final String EXTRA = "EXTRA";

	@Id
	private UUID id;
	@Column(name = "subscription_id", nullable = false)
	private UUID subscriptionId;
	@Column(name = "cycle_number", nullable = false)
	private int cycleNumber;
	@Column(nullable = false, length = 20)
	private String kind;
	@Column(name = "scheduled_on", nullable = false)
	private LocalDate scheduledOn;
	@Column(name = "order_id", nullable = false)
	private UUID orderId;
	@Column(name = "delivery_id", nullable = false)
	private UUID deliveryId;
	@Column(name = "created_at", nullable = false)
	private Instant createdAt;

	protected SubscriptionDelivery() {}

	public SubscriptionDelivery(UUID subscriptionId, int cycleNumber, String kind, LocalDate scheduledOn,
			UUID orderId, UUID deliveryId, Instant now) {
		this.id = UUID.randomUUID();
		this.subscriptionId = subscriptionId;
		this.cycleNumber = cycleNumber;
		this.kind = kind;
		this.scheduledOn = scheduledOn;
		this.orderId = orderId;
		this.deliveryId = deliveryId;
		this.createdAt = now;
	}

	public UUID getSubscriptionId() { return subscriptionId; }
	public int getCycleNumber() { return cycleNumber; }
	public String getKind() { return kind; }
	public LocalDate getScheduledOn() { return scheduledOn; }
	public UUID getOrderId() { return orderId; }
	public UUID getDeliveryId() { return deliveryId; }
}
