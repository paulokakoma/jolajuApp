package com.jolaju.backend.delivery;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.JpaSpecificationExecutor;
public interface DeliveryRepository extends JpaRepository<Delivery, UUID>, JpaSpecificationExecutor<Delivery> {
	Optional<Delivery> findByOrderId(UUID orderId);
	List<Delivery> findByCourierIdAndScheduledForBetweenOrderByScheduledForAsc(UUID courierId, Instant from, Instant to);
	List<Delivery> findByCourierIdAndStatusInOrderByScheduledForAsc(UUID courierId, List<DeliveryStatus> statuses);

	/** Entregas ainda sem entregador que já deviam ter sido feitas (dia atual ou anteriores). */
	List<Delivery> findByCourierIdIsNullAndStatusInOrderByScheduledForAsc(Collection<DeliveryStatus> statuses);

	List<Delivery> findByCourierIdIsNullAndStatusInAndScheduledForLessThanOrderByScheduledForAsc(
			Collection<DeliveryStatus> statuses, Instant scheduledBefore);
}
