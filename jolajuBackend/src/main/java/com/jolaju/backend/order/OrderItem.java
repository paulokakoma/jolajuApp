package com.jolaju.backend.order;

import java.math.BigDecimal;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.FetchType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;

@Entity
@Table(name = "order_items")
public class OrderItem {
	@Id
	private UUID id;
	@ManyToOne(fetch = FetchType.LAZY, optional = false)
	@JoinColumn(name = "order_id", nullable = false)
	private Order order;
	@Column(name = "product_id")
	private UUID productId;
	@Column(nullable = false, length = 160)
	private String description;
	@Column(nullable = false)
	private int quantity;
	@Column(name = "unit_price", nullable = false, precision = 14, scale = 2)
	private BigDecimal unitPrice;
	@Column(name = "line_total", nullable = false, precision = 14, scale = 2)
	private BigDecimal lineTotal;

	protected OrderItem() {}
	public OrderItem(UUID id, Order order, UUID productId, String description, int quantity, BigDecimal unitPrice, BigDecimal lineTotal) {
		this.id = id; this.order = order; this.productId = productId; this.description = description; this.quantity = quantity; this.unitPrice = unitPrice; this.lineTotal = lineTotal;
	}
	public UUID getId() { return id; }
	public Order getOrder() { return order; }
	public UUID getProductId() { return productId; }
	public String getDescription() { return description; }
	public void update(String description, int quantity, BigDecimal unitPrice) {
		this.description = description; this.quantity = quantity; this.unitPrice = unitPrice;
		this.lineTotal = unitPrice.multiply(BigDecimal.valueOf(quantity));
	}
	public int getQuantity() { return quantity; }
	public BigDecimal getUnitPrice() { return unitPrice; }
	public BigDecimal getLineTotal() { return lineTotal; }
}
