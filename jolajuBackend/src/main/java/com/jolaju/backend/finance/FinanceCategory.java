package com.jolaju.backend.finance;
import java.time.Instant; import java.util.UUID;
import jakarta.persistence.*;
/** Apagar marca deleted_at; a linha deixa de aparecer em todas as consultas. */
@org.hibernate.annotations.SoftDelete(strategy = org.hibernate.annotations.SoftDeleteType.TIMESTAMP, columnName = "deleted_at")
@Entity @Table(name = "finance_categories")
public class FinanceCategory {
	@Id private UUID id;
	@Column(nullable=false,length=80) private String name;
	@Enumerated(EnumType.STRING) @Column(nullable=false,length=10) private MovementType type;
	@Column(nullable=false) private boolean active;
	@Column(name="created_at",nullable=false) private Instant createdAt;
	@Column(name="updated_at",nullable=false) private Instant updatedAt;
	protected FinanceCategory() {}
	public FinanceCategory(UUID id,String name,MovementType type,boolean active,Instant now){this.id=id;this.name=name;this.type=type;this.active=active;this.createdAt=now;this.updatedAt=now;}
	public void update(String name,MovementType type,boolean active,Instant now){this.name=name;this.type=type;this.active=active;this.updatedAt=now;}
	public UUID getId(){return id;} public String getName(){return name;} public MovementType getType(){return type;} public boolean isActive(){return active;} public Instant getCreatedAt(){return createdAt;} public Instant getUpdatedAt(){return updatedAt;}
}
