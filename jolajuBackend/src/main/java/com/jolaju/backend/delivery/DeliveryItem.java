package com.jolaju.backend.delivery;

import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.FetchType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;

@Entity
@Table(name = "delivery_items")
public class DeliveryItem {
	@Id
	private UUID id;
	@ManyToOne(fetch = FetchType.LAZY, optional = false)
	@JoinColumn(name = "delivery_id", nullable = false)
	private Delivery delivery;
	@Column(name = "order_item_id")
	private UUID orderItemId;
	@Column(name = "product_id")
	private UUID productId;
	@Column(nullable = false, length = 160)
	private String description;
	@Column(name = "quantity_ordered", nullable = false)
	private int quantityOrdered;
	@Column(name = "quantity_delivered", nullable = false)
	private int quantityDelivered;
	protected DeliveryItem() {}
	public DeliveryItem(UUID id, Delivery delivery, UUID orderItemId, UUID productId, String description, int quantityOrdered) {
		this.id = id; this.delivery = delivery; this.orderItemId = orderItemId; this.productId = productId; this.description = description; this.quantityOrdered = quantityOrdered; this.quantityDelivered = 0;
	}
	public void deliver(int quantity) { this.quantityDelivered = quantity; }
	public void reorder(String description, int quantity) { this.description = description; this.quantityOrdered = quantity; }
	public UUID getId() { return id; }
	public Delivery getDelivery() { return delivery; }
	public UUID getOrderItemId() { return orderItemId; }
	public UUID getProductId() { return productId; }
	public String getDescription() { return description; }
	public int getQuantityOrdered() { return quantityOrdered; }
	public int getQuantityDelivered() { return quantityDelivered; }
}
