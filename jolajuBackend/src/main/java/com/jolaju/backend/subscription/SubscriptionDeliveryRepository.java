package com.jolaju.backend.subscription;

import java.util.List;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface SubscriptionDeliveryRepository extends JpaRepository<SubscriptionDelivery, UUID> {
	List<SubscriptionDelivery> findBySubscriptionIdOrderByScheduledOnAsc(UUID subscriptionId);

	List<SubscriptionDelivery> findBySubscriptionIdAndCycleNumber(UUID subscriptionId, int cycleNumber);

	List<SubscriptionDelivery> findByDeliveryId(UUID deliveryId);
}
