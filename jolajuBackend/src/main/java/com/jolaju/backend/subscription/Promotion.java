package com.jolaju.backend.subscription;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/** Promoção: desconto em percentagem e/ou abastecimentos grátis. */
/** Apagar marca deleted_at; a linha deixa de aparecer em todas as consultas. */
@org.hibernate.annotations.SoftDelete(strategy = org.hibernate.annotations.SoftDeleteType.TIMESTAMP, columnName = "deleted_at")
@Entity
@Table(name = "promotions")
public class Promotion {
	@Id
	private UUID id;
	@Column(nullable = false, length = 120)
	private String name;
	@Column(name = "discount_percent", nullable = false, precision = 5, scale = 2)
	private BigDecimal discountPercent;
	@Column(name = "free_refills", nullable = false)
	private int freeRefills;
	@Column(name = "starts_on")
	private LocalDate startsOn;
	@Column(name = "ends_on")
	private LocalDate endsOn;
	@Column(nullable = false)
	private boolean active;
	@Column(name = "created_at", nullable = false)
	private Instant createdAt;
	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	protected Promotion() {}

	public Promotion(UUID id, Instant now) {
		this.id = id;
		this.createdAt = now;
		this.updatedAt = now;
	}

	public void update(String name, BigDecimal discountPercent, int freeRefills, LocalDate startsOn,
			LocalDate endsOn, boolean active, Instant now) {
		this.name = name;
		this.discountPercent = discountPercent;
		this.freeRefills = freeRefills;
		this.startsOn = startsOn;
		this.endsOn = endsOn;
		this.active = active;
		this.updatedAt = now;
	}

	/** Válida no dia [day]: ativa e dentro das datas (quando definidas). */
	public boolean isValidOn(LocalDate day) {
		return active && (startsOn == null || !day.isBefore(startsOn)) && (endsOn == null || !day.isAfter(endsOn));
	}

	public UUID getId() { return id; }
	public String getName() { return name; }
	public BigDecimal getDiscountPercent() { return discountPercent; }
	public int getFreeRefills() { return freeRefills; }
	public LocalDate getStartsOn() { return startsOn; }
	public LocalDate getEndsOn() { return endsOn; }
	public boolean isActive() { return active; }
}
