package com.jolaju.backend.delivery;
import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
public interface DeliveryOccurrenceRepository extends JpaRepository<DeliveryOccurrence, UUID> {
	List<DeliveryOccurrence> findByDeliveryIdOrderByCreatedAtDesc(UUID deliveryId);
}
