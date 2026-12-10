package com.jolaju.backend.bottle;

import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface BottleTypeRepository extends JpaRepository<BottleType, UUID> {
	Optional<BottleType> findByNameIgnoreCase(String name);
	boolean existsByNameIgnoreCase(String name);
}
