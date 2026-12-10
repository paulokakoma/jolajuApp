package com.jolaju.backend.delivery;
import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
public interface DeliveryItemRepository extends JpaRepository<DeliveryItem, UUID> {
	List<DeliveryItem> findByDelivery_Id(UUID deliveryId);
}
