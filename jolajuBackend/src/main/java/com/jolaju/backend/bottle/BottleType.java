package com.jolaju.backend.bottle;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "bottle_types")
public class BottleType {

	@Id
	private UUID id;

	@Column(nullable = false, unique = true, length = 80)
	private String name;

	@Column(name = "capacity_liters", nullable = false)
	private int capacityLiters;

	@Column(nullable = false)
	private boolean active;

	@Column(name = "created_at", nullable = false)
	private Instant createdAt;

	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	protected BottleType() {
	}

	public BottleType(UUID id, String name, int capacityLiters, boolean active, Instant now) {
		this.id = id;
		this.name = name;
		this.capacityLiters = capacityLiters;
		this.active = active;
		this.createdAt = now;
		this.updatedAt = now;
	}

	public void update(String name, int capacityLiters, boolean active, Instant now) {
		this.name = name;
		this.capacityLiters = capacityLiters;
		this.active = active;
		this.updatedAt = now;
	}

	public UUID getId() { return id; }
	public String getName() { return name; }
	public int getCapacityLiters() { return capacityLiters; }
	public boolean isActive() { return active; }
	public Instant getCreatedAt() { return createdAt; }
	public Instant getUpdatedAt() { return updatedAt; }
}
