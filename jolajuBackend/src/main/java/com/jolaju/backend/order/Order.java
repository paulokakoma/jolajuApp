package com.jolaju.backend.order;

import java.math.BigDecimal;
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
@Table(name = "orders")
public class Order {
	@Id
	private UUID id;
	@Column(nullable = false, unique = true, length = 20)
	private String code;
	@Column(name = "client_id", nullable = false)
	private UUID clientId;
	@Enumerated(EnumType.STRING)
	@Column(nullable = false, length = 30)
	private OrderStatus status;
	@Column(name = "address_snapshot", nullable = false, length = 300)
	private String addressSnapshot;
	@Column(name = "delivery_window", length = 120)
	private String deliveryWindow;
	@Column(length = 500)
	private String notes;
	@Column(name = "total_amount", nullable = false, precision = 14, scale = 2)
	private BigDecimal totalAmount;
	@Enumerated(EnumType.STRING)
	@Column(nullable = false, length = 30)
	private OrderSource source;
	@Column(name = "created_by")
	private UUID createdBy;
	@Column(name = "created_at", nullable = false)
	private Instant createdAt;
	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;
	@Version
	@Column(nullable = false)
	private long version;

	protected Order() {}

	public Order(UUID id, String code, UUID clientId, OrderStatus status, String addressSnapshot,
			String deliveryWindow, String notes, BigDecimal totalAmount, OrderSource source, UUID createdBy, Instant now) {
		this.id = id;
		this.code = code;
		this.clientId = clientId;
		this.status = status;
		this.addressSnapshot = addressSnapshot;
		this.deliveryWindow = deliveryWindow;
		this.notes = notes;
		this.totalAmount = totalAmount;
		this.source = source;
		this.createdBy = createdBy;
		this.createdAt = now;
		this.updatedAt = now;
	}

	public void changeStatus(OrderStatus status, Instant now) { this.status = status; this.updatedAt = now; }
	public void update(String addressSnapshot, String deliveryWindow, String notes, BigDecimal totalAmount, Instant now) {
		this.addressSnapshot = addressSnapshot; this.deliveryWindow = deliveryWindow; this.notes = notes; this.totalAmount = totalAmount; this.updatedAt = now;
	}

	public UUID getId() { return id; }
	public String getCode() { return code; }
	public UUID getClientId() { return clientId; }
	public OrderStatus getStatus() { return status; }
	public String getAddressSnapshot() { return addressSnapshot; }
	public String getDeliveryWindow() { return deliveryWindow; }
	public String getNotes() { return notes; }
	public BigDecimal getTotalAmount() { return totalAmount; }
	public OrderSource getSource() { return source; }
	public UUID getCreatedBy() { return createdBy; }
	public Instant getCreatedAt() { return createdAt; }
	public Instant getUpdatedAt() { return updatedAt; }
}
