package com.jolaju.backend.subscription;

import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface PromotionRepository extends JpaRepository<Promotion, UUID> {}
