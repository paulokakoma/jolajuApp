package com.jolaju.backend.subscription;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/** Plano mensal: N abastecimentos de X em X dias, por um preço. */
/** Apagar marca deleted_at; a linha deixa de aparecer em todas as consultas. */
@org.hibernate.annotations.SoftDelete(strategy = org.hibernate.annotations.SoftDeleteType.TIMESTAMP, columnName = "deleted_at")
@Entity
@Table(name = "plans")
public class Plan {
	@Id
	private UUID id;
	@Column(nullable = false, length = 120)
	private String name;
	@Column(name = "refills_per_cycle", nullable = false)
	private int refillsPerCycle;
	@Column(name = "interval_days", nullable = false)
	private int intervalDays;
	@Column(name = "bottles_per_refill", nullable = false)
	private int bottlesPerRefill;
	@Column(nullable = false, precision = 14, scale = 2)
	private BigDecimal price;
	@Column(nullable = false)
	private boolean active;
	@Column(name = "created_at", nullable = false)
	private Instant createdAt;
	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	protected Plan() {}

	public Plan(UUID id, Instant now) {
		this.id = id;
		this.createdAt = now;
		this.updatedAt = now;
	}

	public void update(String name, int refillsPerCycle, int intervalDays, int bottlesPerRefill, BigDecimal price,
			boolean active, Instant now) {
		this.name = name;
		this.refillsPerCycle = refillsPerCycle;
		this.intervalDays = intervalDays;
		this.bottlesPerRefill = bottlesPerRefill;
		this.price = price;
		this.active = active;
		this.updatedAt = now;
	}

	public UUID getId() { return id; }
	public String getName() { return name; }
	public int getRefillsPerCycle() { return refillsPerCycle; }
	public int getIntervalDays() { return intervalDays; }
	public int getBottlesPerRefill() { return bottlesPerRefill; }
	public BigDecimal getPrice() { return price; }
	public boolean isActive() { return active; }
}
