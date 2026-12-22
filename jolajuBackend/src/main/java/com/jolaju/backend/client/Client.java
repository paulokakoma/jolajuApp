package com.jolaju.backend.client;

import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Index;
import jakarta.persistence.Table;
import jakarta.persistence.Version;

@Entity
@Table(name = "clients", indexes = {
		@Index(name = "idx_clients_phone", columnList = "phone"),
		@Index(name = "idx_clients_status", columnList = "status"),
		@Index(name = "idx_clients_created_at", columnList = "created_at")
})
public class Client {

	@Id
	private UUID id;

	@Column(nullable = false, unique = true, length = 20)
	private String code;

	@Column(nullable = false, length = 120)
	private String name;

	@Column(nullable = false, length = 16)
	private String phone;

	@Column(name = "phone_raw", nullable = false, length = 40)
	private String phoneRaw;

	@Column(nullable = false, length = 80)
	private String block;

	@Enumerated(EnumType.STRING)
	@Column(name = "residence_type", nullable = false, length = 30)
	private ResidenceType residenceType;

	@Column(length = 80)
	private String building;

	@Column(length = 30)
	private String apartment;

	@Column(name = "location_reference", nullable = false, length = 200)
	private String locationReference;

	@Column(length = 500)
	private String notes;

	@Enumerated(EnumType.STRING)
	@Column(nullable = false, length = 20)
	private ClientStatus status;

	@Enumerated(EnumType.STRING)
	@Column(nullable = false, length = 30)
	private ClientSource source;

	@Column(name = "campaign_id")
	private UUID campaignId;

	@Column(name = "registered_by")
	private UUID registeredBy;

	@Column(name = "consent_operational", nullable = false)
	private boolean consentOperational;

	@Column(name = "consent_marketing", nullable = false)
	private boolean consentMarketing;

	@Column(name = "consent_version", length = 40)
	private String consentVersion;

	@Column(name = "inactive_at")
	private Instant inactiveAt;

	/** SUBSCRITO ou ANONIMO (nulo nos clientes antigos). */
	@Column(name = "customer_type", length = 20)
	private String customerType;

	@Column(name = "created_at", nullable = false)
	private Instant createdAt;

	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	/** Apagado pela gestão: sai das listas, mas o histórico mantém-se. */
	@Column(name = "deleted_at")
	private Instant deletedAt;

	@Version
	@Column(nullable = false)
	private long version;

	protected Client() {
	}

	public Client(UUID id, String code, String name, String phone, String phoneRaw, String block,
			ResidenceType residenceType, String building, String apartment, String locationReference,
			String notes, ClientStatus status, ClientSource source, UUID campaignId, UUID registeredBy,
			boolean consentOperational, boolean consentMarketing, String consentVersion, Instant createdAt) {
		this.id = id;
		this.code = code;
		this.name = name;
		this.phone = phone;
		this.phoneRaw = phoneRaw;
		this.block = block;
		this.residenceType = residenceType;
		this.building = building;
		this.apartment = apartment;
		this.locationReference = locationReference;
		this.notes = notes;
		this.status = status;
		this.source = source;
		this.campaignId = campaignId;
		this.registeredBy = registeredBy;
		this.consentOperational = consentOperational;
		this.consentMarketing = consentMarketing;
		this.consentVersion = consentVersion;
		this.createdAt = createdAt;
		this.updatedAt = createdAt;
	}

	public void changeStatus(ClientStatus newStatus, Instant when) {
		this.status = newStatus;
		this.inactiveAt = newStatus == ClientStatus.INATIVO ? when : null;
		this.updatedAt = when;
	}

	/** Dados alteráveis pela gestão (o código e a origem não mudam). */
	public void update(String name, String phone, String phoneRaw, String block, ResidenceType residenceType,
			String building, String apartment, String locationReference, String notes, String customerType,
			Instant when) {
		this.name = name;
		this.phone = phone;
		this.phoneRaw = phoneRaw;
		this.block = block;
		this.residenceType = residenceType;
		this.building = building;
		this.apartment = apartment;
		this.locationReference = locationReference;
		this.notes = notes;
		if (customerType != null) {
			this.customerType = customerType;
		}
		this.updatedAt = when;
	}

	public void delete(Instant when) {
		this.deletedAt = when;
		this.updatedAt = when;
	}

	public Instant getDeletedAt() {
		return deletedAt;
	}

	public boolean isDeleted() {
		return deletedAt != null;
	}

	public UUID getId() {
		return id;
	}

	public String getCode() {
		return code;
	}

	public String getName() {
		return name;
	}

	public String getPhone() {
		return phone;
	}

	public String getPhoneRaw() {
		return phoneRaw;
	}

	public String getBlock() {
		return block;
	}

	public ResidenceType getResidenceType() {
		return residenceType;
	}

	public String getBuilding() {
		return building;
	}

	public String getApartment() {
		return apartment;
	}

	public String getLocationReference() {
		return locationReference;
	}

	public String getNotes() {
		return notes;
	}

	public ClientStatus getStatus() {
		return status;
	}

	public ClientSource getSource() {
		return source;
	}

	public UUID getCampaignId() {
		return campaignId;
	}

	public UUID getRegisteredBy() {
		return registeredBy;
	}

	public boolean isConsentOperational() {
		return consentOperational;
	}

	public boolean isConsentMarketing() {
		return consentMarketing;
	}

	public String getConsentVersion() {
		return consentVersion;
	}

	public Instant getInactiveAt() {
		return inactiveAt;
	}

	public Instant getCreatedAt() {
		return createdAt;
	}

	public Instant getUpdatedAt() {
		return updatedAt;
	}


	public String getCustomerType() {
		return customerType;
	}

	public void setCustomerType(String customerType) {
		this.customerType = customerType;
	}
}
