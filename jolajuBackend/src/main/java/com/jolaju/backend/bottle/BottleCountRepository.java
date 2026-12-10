package com.jolaju.backend.bottle;

import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface BottleCountRepository extends JpaRepository<BottleCount, UUID> {
}
