package com.jolaju.backend.bottle;

import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.FetchType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;

@Entity
@Table(name = "bottle_count_items")
public class BottleCountItem {

	@Id
	private UUID id;

	@ManyToOne(fetch = FetchType.LAZY, optional = false)
	@JoinColumn(name = "count_id", nullable = false)
	private BottleCount count;

	@ManyToOne(fetch = FetchType.LAZY, optional = false)
	@JoinColumn(name = "bottle_type_id", nullable = false)
	private BottleType bottleType;

	@Enumerated(EnumType.STRING)
	@Column(name = "physical_state", nullable = false, length = 20)
	private BottleState physicalState;

	@Column(name = "counted_quantity", nullable = false)
	private int countedQuantity;

	@Column(name = "system_quantity", nullable = false)
	private int systemQuantity;

	@Column(name = "difference_quantity", nullable = false)
	private int differenceQuantity;

	protected BottleCountItem() {
	}

	public BottleCountItem(UUID id, BottleCount count, BottleType bottleType, BottleState physicalState,
			int countedQuantity, int systemQuantity) {
		this.id = id;
		this.count = count;
		this.bottleType = bottleType;
		this.physicalState = physicalState;
		this.countedQuantity = countedQuantity;
		this.systemQuantity = systemQuantity;
		this.differenceQuantity = countedQuantity - systemQuantity;
	}

	public UUID getId() { return id; }
	public BottleCount getCount() { return count; }
	public BottleType getBottleType() { return bottleType; }
	public BottleState getPhysicalState() { return physicalState; }
	public int getCountedQuantity() { return countedQuantity; }
	public int getSystemQuantity() { return systemQuantity; }
	public int getDifferenceQuantity() { return differenceQuantity; }
}
