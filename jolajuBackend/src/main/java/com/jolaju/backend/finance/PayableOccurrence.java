package com.jolaju.backend.finance;
import java.math.BigDecimal; import java.time.Instant; import java.time.LocalDate; import java.util.UUID;
import jakarta.persistence.*;
/** Apagar marca deleted_at; a linha deixa de aparecer em todas as consultas. */
@org.hibernate.annotations.SoftDelete(strategy = org.hibernate.annotations.SoftDeleteType.TIMESTAMP, columnName = "deleted_at")
@Entity @Table(name="payable_occurrences")
public class PayableOccurrence {
	@Id private UUID id;
	@Column(name="payable_id",nullable=false) private UUID payableId;
	@Column(nullable=false,length=7) private String period;
	@Column(name="due_date",nullable=false) private LocalDate dueDate;
	@Column(name="alert_date",nullable=false) private LocalDate alertDate;
	@Column(name="expected_amount",nullable=false,precision=14,scale=2) private BigDecimal expectedAmount;
	@Column(name="confirmed_amount",precision=14,scale=2) private BigDecimal confirmedAmount;
	@Column(name="paid_amount",nullable=false,precision=14,scale=2) private BigDecimal paidAmount;
	@Enumerated(EnumType.STRING) @Column(nullable=false,length=20) private PayableOccurrenceStatus status;
	@Column(name="paid_at") private Instant paidAt;
	@Column(name="cancelled_reason",length=300) private String cancelledReason;
	@Column(name="created_at",nullable=false) private Instant createdAt;
	@Column(name="updated_at",nullable=false) private Instant updatedAt;
	protected PayableOccurrence() {}
	public PayableOccurrence(UUID id,UUID payableId,String period,LocalDate dueDate,LocalDate alertDate,BigDecimal expectedAmount,PayableOccurrenceStatus status,Instant now){
		this.id=id;this.payableId=payableId;this.period=period;this.dueDate=dueDate;this.alertDate=alertDate;this.expectedAmount=expectedAmount;this.paidAmount=BigDecimal.ZERO;this.status=status;this.createdAt=now;this.updatedAt=now;}
	public void pay(BigDecimal amount,Instant when,PayableOccurrenceStatus resultingStatus,Instant now){this.paidAmount=this.paidAmount.add(amount); this.confirmedAmount=amount; this.status=resultingStatus; this.paidAt=resultingStatus==PayableOccurrenceStatus.PAGA?when:this.paidAt; this.updatedAt=now;}
	public void reschedule(LocalDate dueDate,LocalDate alertDate,BigDecimal expectedAmount,Instant now){this.dueDate=dueDate;this.alertDate=alertDate;this.expectedAmount=expectedAmount;this.updatedAt=now;}
	public void markCancelled(String reason,Instant now){this.status=PayableOccurrenceStatus.CANCELADA; this.cancelledReason=reason; this.updatedAt=now;}
	public void reopen(Instant now){this.status=PayableOccurrenceStatus.PENDENTE; this.paidAmount=BigDecimal.ZERO; this.confirmedAmount=null; this.paidAt=null; this.updatedAt=now;}
	public void setStatus(PayableOccurrenceStatus status,Instant now){this.status=status; this.updatedAt=now;}
	public UUID getId(){return id;} public UUID getPayableId(){return payableId;} public String getPeriod(){return period;} public LocalDate getDueDate(){return dueDate;} public LocalDate getAlertDate(){return alertDate;} public BigDecimal getExpectedAmount(){return expectedAmount;} public BigDecimal getConfirmedAmount(){return confirmedAmount;} public BigDecimal getPaidAmount(){return paidAmount;} public PayableOccurrenceStatus getStatus(){return status;} public Instant getPaidAt(){return paidAt;} public String getCancelledReason(){return cancelledReason;} public Instant getCreatedAt(){return createdAt;} public Instant getUpdatedAt(){return updatedAt;}
}
