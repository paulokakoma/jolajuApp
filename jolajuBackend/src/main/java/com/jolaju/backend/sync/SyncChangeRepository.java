package com.jolaju.backend.sync;

import java.util.List;
import java.util.Optional;

import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

public interface SyncChangeRepository extends JpaRepository<SyncChange, Long> {

	List<SyncChange> findByServerSequenceGreaterThanOrderByServerSequenceAsc(long cursor, Pageable pageable);

	long countByServerSequenceGreaterThan(long cursor);

	Optional<SyncChange> findTopByOrderByServerSequenceDesc();

	List<SyncChange> findByServerSequenceGreaterThanAndEntityTypeInOrderByServerSequenceAsc(long serverSequence,
			java.util.Collection<String> entityTypes, Pageable pageable);
}
