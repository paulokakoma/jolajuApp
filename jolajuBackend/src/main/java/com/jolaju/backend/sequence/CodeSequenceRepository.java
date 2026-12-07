package com.jolaju.backend.sequence;

import java.util.Optional;

import jakarta.persistence.LockModeType;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface CodeSequenceRepository extends JpaRepository<CodeSequence, String> {

	@Lock(LockModeType.PESSIMISTIC_WRITE)
	@Query("select sequence from CodeSequence sequence where sequence.name = :name")
	Optional<CodeSequence> findForUpdate(@Param("name") String name);

}
