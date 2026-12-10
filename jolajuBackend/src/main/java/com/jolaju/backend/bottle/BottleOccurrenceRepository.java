package com.jolaju.backend.bottle;

import java.util.List;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface BottleOccurrenceRepository extends JpaRepository<BottleOccurrence, UUID> {
	List<BottleOccurrence> findByStatusOrderByCreatedAtDesc(BottleOccurrenceStatus status);
}
