package com.jolaju.backend.finance;
import java.time.Instant; import java.util.List; import java.util.UUID;
import org.springframework.data.domain.Page; import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository; import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
import org.springframework.data.jpa.repository.Query; import org.springframework.data.repository.query.Param;
public interface FinanceMovementRepository extends JpaRepository<FinanceMovement, UUID>, JpaSpecificationExecutor<FinanceMovement> {
	Page<FinanceMovement> findByOccurredAtBetween(Instant from, Instant to, Pageable pageable);
	List<FinanceMovement> findByPayableOccurrenceId(UUID payableOccurrenceId);
	boolean existsByReversedMovementId(UUID reversedMovementId);
	@Query("select coalesce(sum(case when m.movementType='ENTRADA' then m.amount else -m.amount end),0) from FinanceMovement m")
	java.math.BigDecimal netBalance();
	@Query("select coalesce(sum(m.amount),0) from FinanceMovement m where m.movementType=:type and m.occurredAt >= :from and m.occurredAt < :to")
	java.math.BigDecimal sumByTypeBetween(@Param("type") MovementType type, @Param("from") Instant from, @Param("to") Instant to);
	@Query("select m.categoryId, m.movementType, sum(m.amount) from FinanceMovement m where m.occurredAt >= :from and m.occurredAt < :to group by m.categoryId, m.movementType")
	List<Object[]> sumByCategoryBetween(@Param("from") Instant from, @Param("to") Instant to);
}
