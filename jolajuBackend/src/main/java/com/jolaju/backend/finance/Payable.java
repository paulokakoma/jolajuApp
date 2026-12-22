package com.jolaju.backend.finance;
import java.math.BigDecimal; import java.time.Instant; import java.time.LocalDate; import java.util.UUID;
import jakarta.persistence.*;
/** Apagar marca deleted_at; a linha deixa de aparecer em todas as consultas. */
@org.hibernate.annotations.SoftDelete(strategy = org.hibernate.annotations.SoftDeleteType.TIMESTAMP, columnName = "deleted_at")
@Entity @Table(name="payables")
public class Payable {
	@Id private UUID id;
	@Column(nullable=false,length=120) private String name;
	@Column(nullable=false,length=120) private String payee;
	@Column(name="category_id",nullable=false) private UUID categoryId;
	@Enumerated(EnumType.STRING) @Column(name="payable_type",nullable=false,length=20) private PayableType payableType;
	@Column(name="estimated_amount",nullable=false,precision=14,scale=2) private BigDecimal estimatedAmount;
	@Column(name="fixed_amount",precision=14,scale=2) private BigDecimal fixedAmount;
	@Column(name="due_day",nullable=false) private int dueDay;
	@Column(name="alert_day") private Integer alertDay;
	@Column(name="alert_days_before") private Integer alertDaysBefore;
	@Enumerated(EnumType.STRING) @Column(nullable=false,length=20) private PayableRecurrence recurrence;
	@Column(name="start_date",nullable=false) private LocalDate startDate;
	@Column(name="end_date") private LocalDate endDate;
	@Column(name="responsible_id") private UUID responsibleId;
	@Column(length=500) private String notes;
	@Column(nullable=false) private boolean active;
	@Column(name="created_at",nullable=false) private Instant createdAt;
	@Column(name="updated_at",nullable=false) private Instant updatedAt;
	protected Payable() {}
	public Payable(UUID id,String name,String payee,UUID categoryId,PayableType payableType,BigDecimal estimatedAmount,BigDecimal fixedAmount,int dueDay,Integer alertDay,Integer alertDaysBefore,PayableRecurrence recurrence,LocalDate startDate,LocalDate endDate,UUID responsibleId,String notes,Instant now){
		this.id=id;this.name=name;this.payee=payee;this.categoryId=categoryId;this.payableType=payableType;this.estimatedAmount=estimatedAmount;this.fixedAmount=fixedAmount;this.dueDay=dueDay;this.alertDay=alertDay;this.alertDaysBefore=alertDaysBefore;this.recurrence=recurrence;this.startDate=startDate;this.endDate=endDate;this.responsibleId=responsibleId;this.notes=notes;this.active=true;this.createdAt=now;this.updatedAt=now;}
	public void update(String name,String payee,UUID categoryId,PayableType payableType,BigDecimal estimatedAmount,BigDecimal fixedAmount,int dueDay,Integer alertDay,Integer alertDaysBefore,PayableRecurrence recurrence,LocalDate startDate,LocalDate endDate,UUID responsibleId,String notes,Instant now){
		this.name=name;this.payee=payee;this.categoryId=categoryId;this.payableType=payableType;this.estimatedAmount=estimatedAmount;this.fixedAmount=fixedAmount;this.dueDay=dueDay;this.alertDay=alertDay;this.alertDaysBefore=alertDaysBefore;this.recurrence=recurrence;this.startDate=startDate;this.endDate=endDate;this.responsibleId=responsibleId;this.notes=notes;this.updatedAt=now;
	}
	public void deactivate(Instant now){this.active=false;this.updatedAt=now;}
	public UUID getId(){return id;} public String getName(){return name;} public String getPayee(){return payee;} public UUID getCategoryId(){return categoryId;} public PayableType getPayableType(){return payableType;} public BigDecimal getEstimatedAmount(){return estimatedAmount;} public BigDecimal getFixedAmount(){return fixedAmount;} public int getDueDay(){return dueDay;} public Integer getAlertDay(){return alertDay;} public Integer getAlertDaysBefore(){return alertDaysBefore;} public PayableRecurrence getRecurrence(){return recurrence;} public LocalDate getStartDate(){return startDate;} public LocalDate getEndDate(){return endDate;} public UUID getResponsibleId(){return responsibleId;} public String getNotes(){return notes;} public boolean isActive(){return active;} public Instant getCreatedAt(){return createdAt;} public Instant getUpdatedAt(){return updatedAt;}
}
