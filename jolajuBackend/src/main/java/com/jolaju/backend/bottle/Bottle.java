package com.jolaju.backend.bottle;

import java.time.Instant;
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
import jakarta.persistence.Version;

@Entity
@Table(name = "bottles")
public class Bottle {

	@Id
	private UUID id;

	@Column(nullable = false, unique = true, length = 40)
	private String code;

	@ManyToOne(fetch = FetchType.LAZY, optional = false)
	@JoinColumn(name = "bottle_type_id", nullable = false)
	private BottleType bottleType;

	@Enumerated(EnumType.STRING)
	@Column(name = "physical_state", nullable = false, length = 20)
	private BottleState physicalState;

	@Enumerated(EnumType.STRING)
	@Column(name = "holder_type", nullable = false, length = 20)
	private HolderType holderType;

	@Column(name = "holder_id")
	private UUID holderId;

	/** Último cliente que teve o garrafão (controlo de danos). */
	@Column(name = "last_client_id")
	private UUID lastClientId;

	@Column(name = "last_client_name", length = 120)
	private String lastClientName;

	@Column(name = "last_returned_at")
	private Instant lastReturnedAt;

	@Enumerated(EnumType.STRING)
	@Column(nullable = false, length = 20)
	private BottleCondition condition;

	@Column(nullable = false)
	private boolean active;

	@Column(nullable = false)
	private boolean provisional;

	@Column(name = "acquired_at", nullable = false)
	private Instant acquiredAt;

	@Column(name = "created_at", nullable = false)
	private Instant createdAt;

	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	@Column(name = "deleted_at")
	private Instant deletedAt;

	@Version
	@Column(nullable = false)
	private long version;

	protected Bottle() {
	}

	public Bottle(UUID id, String code, BottleType bottleType, BottleState physicalState,
			HolderType holderType, UUID holderId, BottleCondition condition, boolean provisional, Instant now) {
		this.id = id;
		this.code = code;
		this.bottleType = bottleType;
		this.physicalState = physicalState;
		this.holderType = holderType;
		this.holderId = holderId;
		this.condition = condition;
		this.active = true;
		this.provisional = provisional;
		this.acquiredAt = now;
		this.createdAt = now;
		this.updatedAt = now;
	}

	public void apply(BottleState newState, HolderType newHolderType, UUID newHolderId,
			BottleCondition newCondition, Instant now) {
		this.physicalState = newState;
		this.holderType = newHolderType;
		this.holderId = newHolderId;
		this.condition = newCondition;
		this.updatedAt = now;
	}

	/** O garrafão saiu do cliente [clientId] (recolha). */
	public void returnedFrom(UUID clientId, String clientName, Instant now) {
		this.lastClientId = clientId;
		this.lastClientName = clientName;
		this.lastReturnedAt = now;
	}

	public UUID getLastClientId() { return lastClientId; }
	public String getLastClientName() { return lastClientName; }
	public Instant getLastReturnedAt() { return lastReturnedAt; }

	public void markRegularized(String newCode, Instant now) {
		this.code = newCode;
		this.provisional = false;
		this.updatedAt = now;
	}

	/** Correção feita pela gestão: etiqueta, tipo e condição. */
	public void update(String newCode, BottleType newType, BottleCondition newCondition, Instant now) {
		this.code = newCode;
		this.bottleType = newType;
		this.condition = newCondition;
		this.updatedAt = now;
	}

	/** Sai do stock e das listas; os movimentos antigos ficam. */
	public void delete(Instant now) {
		this.active = false;
		this.deletedAt = now;
		this.updatedAt = now;
	}

	public Instant getDeletedAt() { return deletedAt; }

	public UUID getId() { return id; }
	public String getCode() { return code; }
	public BottleType getBottleType() { return bottleType; }
	public BottleState getPhysicalState() { return physicalState; }
	public HolderType getHolderType() { return holderType; }
	public UUID getHolderId() { return holderId; }
	public BottleCondition getCondition() { return condition; }
	public boolean isActive() { return active; }
	public boolean isProvisional() { return provisional; }
	public Instant getAcquiredAt() { return acquiredAt; }
	public Instant getCreatedAt() { return createdAt; }
	public Instant getUpdatedAt() { return updatedAt; }
}
