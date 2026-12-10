package com.jolaju.backend.finance;
import java.time.LocalDate; import java.util.List; import java.util.Optional; import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
public interface PayableOccurrenceRepository extends JpaRepository<PayableOccurrence, UUID> {
	Optional<PayableOccurrence> findByPayableIdAndPeriod(UUID payableId, String period);
	boolean existsByPayableIdAndPeriod(UUID payableId, String period);
	List<PayableOccurrence> findByPayableIdOrderByDueDateDesc(UUID payableId);
	List<PayableOccurrence> findByPayableIdAndStatusInOrderByDueDateAsc(UUID payableId, List<PayableOccurrenceStatus> statuses);
	List<PayableOccurrence> findByStatusInOrderByDueDateAsc(List<PayableOccurrenceStatus> statuses);
	List<PayableOccurrence> findByAlertDateLessThanEqualAndStatusInOrderByDueDateAsc(LocalDate date, List<PayableOccurrenceStatus> statuses);
	List<PayableOccurrence> findByDueDateLessThanAndStatusIn(LocalDate date, List<PayableOccurrenceStatus> statuses);
}
