package com.jolaju.backend.bottle;

import java.util.List;
import java.util.UUID;

import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

public interface BottleMovementRepository extends JpaRepository<BottleMovement, UUID> {
	Page<BottleMovement> findByBottle_IdOrderByOccurredAtDesc(UUID bottleId, Pageable pageable);
	List<BottleMovement> findByCorrelationIdOrderByOccurredAtAsc(UUID correlationId);
	List<BottleMovement> findByEventId(UUID eventId);
}
