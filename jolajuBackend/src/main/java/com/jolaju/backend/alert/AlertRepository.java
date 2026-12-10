package com.jolaju.backend.alert;

import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface AlertRepository extends JpaRepository<Alert, UUID> {

	Optional<Alert> findByTypeAndOccurrenceId(Alert.Type type, UUID occurrenceId);

	List<Alert> findByOccurrenceIdAndStatusIn(UUID occurrenceId, Collection<Alert.Status> statuses);

	List<Alert> findByStatusInOrderByPriorityDescCreatedAtDesc(Collection<Alert.Status> statuses);
}
