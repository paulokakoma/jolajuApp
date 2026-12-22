package com.jolaju.backend.site;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/**
 * Pedido de um plano feito no site. Estados: PENDENTE → PAGO, ou FALHADO,
 * CANCELADO ou EXPIRADO. Só a PayGo (webhook ou consulta do estado) marca
 * um pedido como pago.
 */
@Entity
@Table(name = "site_orders")
public class SiteOrder {

	public static final String PENDENTE = "PENDENTE";
	public static final String PAGO = "PAGO";
	public static final String FALHADO = "FALHADO";
	public static final String CANCELADO = "CANCELADO";
	public static final String EXPIRADO = "EXPIRADO";

	@Id
	private UUID id;
	@Column(name = "plan_code", nullable = false, length = 40)
	private String planCode;
	@Column(name = "plan_name", nullable = false, length = 120)
	private String planName;
	@Column(nullable = false, precision = 18, scale = 2)
	private BigDecimal amount;
	@Column(name = "customer_name", nullable = false, length = 120)
	private String customerName;
	@Column(name = "company_name", length = 160)
	private String companyName;
	@Column(name = "customer_email", nullable = false, length = 160)
	private String customerEmail;
	@Column(name = "customer_phone", nullable = false, length = 20)
	private String customerPhone;
	@Column(nullable = false, length = 20)
	private String status;
	@Column(name = "paygo_payment_id", length = 60, unique = true)
	private String paygoPaymentId;
	@Column(length = 10)
	private String entity;
	@Column(name = "reference_number", length = 20)
	private String referenceNumber;
	@Column(name = "expires_at")
	private Instant expiresAt;
	@Column(name = "paid_at")
	private Instant paidAt;
	@Column(name = "created_ip", length = 64)
	private String createdIp;
	@Column(name = "created_at", nullable = false)
	private Instant createdAt;
	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	protected SiteOrder() {
	}

	SiteOrder(UUID id, String planCode, String planName, BigDecimal amount, String customerName,
			String companyName, String customerEmail, String customerPhone, String createdIp, Instant now) {
		this.id = id;
		this.planCode = planCode;
		this.planName = planName;
		this.amount = amount;
		this.customerName = customerName;
		this.companyName = companyName;
		this.customerEmail = customerEmail;
		this.customerPhone = customerPhone;
		this.status = PENDENTE;
		this.createdIp = createdIp;
		this.createdAt = now;
		this.updatedAt = now;
	}

	void referenceIssued(String paymentId, String entity, String referenceNumber, Instant expiresAt, Instant now) {
		this.paygoPaymentId = paymentId;
		this.entity = entity;
		this.referenceNumber = referenceNumber;
		this.expiresAt = expiresAt;
		this.updatedAt = now;
	}

	/** Muda de estado só a partir de PENDENTE: um pedido pago nunca volta atrás. */
	boolean settle(String next, Instant now) {
		if (!PENDENTE.equals(status) || PENDENTE.equals(next)) {
			return false;
		}
		this.status = next;
		if (PAGO.equals(next)) {
			this.paidAt = now;
		}
		this.updatedAt = now;
		return true;
	}

	public UUID getId() { return id; }
	public String getPlanCode() { return planCode; }
	public String getPlanName() { return planName; }
	public BigDecimal getAmount() { return amount; }
	public String getCustomerName() { return customerName; }
	public String getCompanyName() { return companyName; }
	public String getCustomerEmail() { return customerEmail; }
	public String getCustomerPhone() { return customerPhone; }
	public String getStatus() { return status; }
	public String getPaygoPaymentId() { return paygoPaymentId; }
	public String getEntity() { return entity; }
	public String getReferenceNumber() { return referenceNumber; }
	public Instant getExpiresAt() { return expiresAt; }
	public Instant getPaidAt() { return paidAt; }
	public Instant getCreatedAt() { return createdAt; }
}
