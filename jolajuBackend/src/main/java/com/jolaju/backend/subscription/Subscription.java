package com.jolaju.backend.subscription;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/**
 * Subscrição de um cliente a um plano. Guarda uma cópia das condições do
 * plano no momento da subscrição (o plano pode mudar depois).
 */
/** Apagar marca deleted_at; a linha deixa de aparecer em todas as consultas. */
@org.hibernate.annotations.SoftDelete(strategy = org.hibernate.annotations.SoftDeleteType.TIMESTAMP, columnName = "deleted_at")
@Entity
@Table(name = "subscriptions")
public class Subscription {
	@Id
	private UUID id;
	@Column(name = "client_id", nullable = false)
	private UUID clientId;
	@Column(name = "plan_id", nullable = false)
	private UUID planId;
	@Column(name = "promotion_id")
	private UUID promotionId;
	@Enumerated(EnumType.STRING)
	@Column(nullable = false, length = 20)
	private SubscriptionStatus status;
	@Column(name = "starts_on", nullable = false)
	private LocalDate startsOn;
	@Column(name = "cycle_number", nullable = false)
	private int cycleNumber;
	@Column(name = "cycle_starts_on", nullable = false)
	private LocalDate cycleStartsOn;
	@Column(name = "cycle_ends_on", nullable = false)
	private LocalDate cycleEndsOn;
	@Column(name = "refills_per_cycle", nullable = false)
	private int refillsPerCycle;
	@Column(name = "free_refills", nullable = false)
	private int freeRefills;
	@Column(name = "interval_days", nullable = false)
	private int intervalDays;
	@Column(name = "bottles_per_refill", nullable = false)
	private int bottlesPerRefill;
	@Column(name = "plan_price", nullable = false, precision = 14, scale = 2)
	private BigDecimal planPrice;
	@Column(name = "discount_percent", nullable = false, precision = 5, scale = 2)
	private BigDecimal discountPercent;
	@Column(nullable = false, precision = 14, scale = 2)
	private BigDecimal price;
	@Column(name = "end_reason", length = 300)
	private String endReason;
	@Column(name = "ended_at")
	private Instant endedAt;
	@Column(name = "created_at", nullable = false)
	private Instant createdAt;
	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	protected Subscription() {}

	public Subscription(UUID id, UUID clientId, Plan plan, Promotion promotion, LocalDate startsOn,
			BigDecimal price, Instant now) {
		this.id = id;
		this.clientId = clientId;
		this.planId = plan.getId();
		this.promotionId = promotion == null ? null : promotion.getId();
		this.status = SubscriptionStatus.ATIVA;
		this.startsOn = startsOn;
		this.cycleNumber = 0;
		this.cycleStartsOn = startsOn;
		this.cycleEndsOn = startsOn;
		this.refillsPerCycle = plan.getRefillsPerCycle();
		this.freeRefills = promotion == null ? 0 : promotion.getFreeRefills();
		this.intervalDays = plan.getIntervalDays();
		this.bottlesPerRefill = plan.getBottlesPerRefill();
		this.planPrice = plan.getPrice();
		this.discountPercent = promotion == null ? BigDecimal.ZERO : promotion.getDiscountPercent();
		this.price = price;
		this.createdAt = now;
		this.updatedAt = now;
	}

	/** Passa ao ciclo seguinte, que começa onde o anterior acabou. */
	public void startCycle(LocalDate starts, int deliveries, Instant now) {
		this.cycleNumber += 1;
		this.cycleStartsOn = starts;
		this.cycleEndsOn = starts.plusDays((long) deliveries * intervalDays);
		this.updatedAt = now;
	}

	public void end(String reason, Instant now) {
		this.status = SubscriptionStatus.ENCERRADA;
		this.endReason = reason;
		this.endedAt = now;
		this.updatedAt = now;
	}

	public UUID getId() { return id; }
	public UUID getClientId() { return clientId; }
	public UUID getPlanId() { return planId; }
	public UUID getPromotionId() { return promotionId; }
	public SubscriptionStatus getStatus() { return status; }
	public LocalDate getStartsOn() { return startsOn; }
	public int getCycleNumber() { return cycleNumber; }
	public LocalDate getCycleStartsOn() { return cycleStartsOn; }
	public LocalDate getCycleEndsOn() { return cycleEndsOn; }
	public int getRefillsPerCycle() { return refillsPerCycle; }
	public int getFreeRefills() { return freeRefills; }
	public int getIntervalDays() { return intervalDays; }
	public int getBottlesPerRefill() { return bottlesPerRefill; }
	public BigDecimal getPlanPrice() { return planPrice; }
	public BigDecimal getDiscountPercent() { return discountPercent; }
	public BigDecimal getPrice() { return price; }
	public String getEndReason() { return endReason; }
	public Instant getEndedAt() { return endedAt; }
	public Instant getCreatedAt() { return createdAt; }
}
