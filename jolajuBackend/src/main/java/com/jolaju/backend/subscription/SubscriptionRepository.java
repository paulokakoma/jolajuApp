package com.jolaju.backend.subscription;

import java.time.LocalDate;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface SubscriptionRepository extends JpaRepository<Subscription, UUID> {
	List<Subscription> findByClientIdOrderByCreatedAtDesc(UUID clientId);

	Optional<Subscription> findFirstByClientIdAndStatus(UUID clientId, SubscriptionStatus status);

	List<Subscription> findByStatusAndCycleEndsOnLessThanEqual(SubscriptionStatus status, LocalDate day);

	List<Subscription> findByStatus(SubscriptionStatus status);
}
