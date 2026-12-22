package com.jolaju.backend.product;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/** Apagar marca deleted_at; a linha deixa de aparecer em todas as consultas. */
@org.hibernate.annotations.SoftDelete(strategy = org.hibernate.annotations.SoftDeleteType.TIMESTAMP, columnName = "deleted_at")
@Entity
@Table(name = "products")
public class Product {
	@Id
	private UUID id;
	@Column(nullable = false, length = 120)
	private String name;
	@Column(name = "size_label", length = 60)
	private String sizeLabel;
	@Column(name = "unit_price", nullable = false, precision = 14, scale = 2)
	private BigDecimal unitPrice;
	@Column(nullable = false)
	private boolean active;
	@Column(name = "created_at", nullable = false)
	private Instant createdAt;
	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	protected Product() {}

	public Product(UUID id, String name, String sizeLabel, BigDecimal unitPrice, boolean active, Instant now) {
		this.id = id;
		this.name = name;
		this.sizeLabel = sizeLabel;
		this.unitPrice = unitPrice;
		this.active = active;
		this.createdAt = now;
		this.updatedAt = now;
	}

	public void update(String name, String sizeLabel, BigDecimal unitPrice, boolean active, Instant now) {
		this.name = name;
		this.sizeLabel = sizeLabel;
		this.unitPrice = unitPrice;
		this.active = active;
		this.updatedAt = now;
	}

	public UUID getId() { return id; }
	public String getName() { return name; }
	public String getSizeLabel() { return sizeLabel; }
	public BigDecimal getUnitPrice() { return unitPrice; }
	public boolean isActive() { return active; }
	public Instant getCreatedAt() { return createdAt; }
	public Instant getUpdatedAt() { return updatedAt; }
}
