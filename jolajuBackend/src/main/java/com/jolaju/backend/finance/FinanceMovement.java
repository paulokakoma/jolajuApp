package com.jolaju.backend.finance;
import java.math.BigDecimal; import java.time.Instant; import java.util.UUID;
import jakarta.persistence.*; 
/** Apagar marca deleted_at; a linha deixa de aparecer em todas as consultas. */
@org.hibernate.annotations.SoftDelete(strategy = org.hibernate.annotations.SoftDeleteType.TIMESTAMP, columnName = "deleted_at")
@Entity @Table(name="finance_movements")
public class FinanceMovement {
	@Id private UUID id;
	@Enumerated(EnumType.STRING) @Column(name="movement_type",nullable=false,length=10) private MovementType movementType;
	@Column(nullable=false,precision=14,scale=2) private BigDecimal amount;
	@Column(name="occurred_at",nullable=false) private Instant occurredAt;
	@Column(name="category_id",nullable=false) private UUID categoryId;
	@Column(nullable=false,length=300) private String description;
	@Enumerated(EnumType.STRING) @Column(name="payment_method",nullable=false,length=30) private PaymentMethod paymentMethod;
	@Column(length=120) private String reference;
	@Column(name="responsible_id") private UUID responsibleId;
	@Column(name="client_id") private UUID clientId;
	@Column(name="order_id") private UUID orderId;
	@Column(name="delivery_id") private UUID deliveryId;
	@Column(name="payable_occurrence_id") private UUID payableOccurrenceId;
	@Column(name="reversed_movement_id") private UUID reversedMovementId;
	@Column(name="device_id",length=120) private String deviceId;
	@Column(name="created_offline",nullable=false) private boolean createdOffline;
	@Column(name="created_at",nullable=false) private Instant createdAt;
	protected FinanceMovement() {}
	/** Correção feita pela gestão. */
	public void update(BigDecimal amount,Instant occurredAt,UUID categoryId,String description,PaymentMethod paymentMethod,String reference){this.amount=amount;this.occurredAt=occurredAt;this.categoryId=categoryId;this.description=description;this.paymentMethod=paymentMethod;this.reference=reference;}
	public FinanceMovement(UUID id,MovementType movementType,BigDecimal amount,Instant occurredAt,UUID categoryId,String description,PaymentMethod paymentMethod,String reference,UUID responsibleId,UUID clientId,UUID orderId,UUID deliveryId,UUID payableOccurrenceId,UUID reversedMovementId,String deviceId,boolean createdOffline,Instant createdAt){
		this.id=id;this.movementType=movementType;this.amount=amount;this.occurredAt=occurredAt;this.categoryId=categoryId;this.description=description;this.paymentMethod=paymentMethod;this.reference=reference;this.responsibleId=responsibleId;this.clientId=clientId;this.orderId=orderId;this.deliveryId=deliveryId;this.payableOccurrenceId=payableOccurrenceId;this.reversedMovementId=reversedMovementId;this.deviceId=deviceId;this.createdOffline=createdOffline;this.createdAt=createdAt;}
	public UUID getId(){return id;} public MovementType getMovementType(){return movementType;} public BigDecimal getAmount(){return amount;} public Instant getOccurredAt(){return occurredAt;} public UUID getCategoryId(){return categoryId;} public String getDescription(){return description;} public PaymentMethod getPaymentMethod(){return paymentMethod;} public String getReference(){return reference;} public UUID getResponsibleId(){return responsibleId;} public UUID getClientId(){return clientId;} public UUID getOrderId(){return orderId;} public UUID getDeliveryId(){return deliveryId;} public UUID getPayableOccurrenceId(){return payableOccurrenceId;} public UUID getReversedMovementId(){return reversedMovementId;} public String getDeviceId(){return deviceId;} public boolean isCreatedOffline(){return createdOffline;} public Instant getCreatedAt(){return createdAt;}
}
