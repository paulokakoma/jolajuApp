package com.jolaju.backend.site;

import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface SiteOrderRepository extends JpaRepository<SiteOrder, UUID> {

	Optional<SiteOrder> findByPaygoPaymentId(String paygoPaymentId);

	List<SiteOrder> findTop100ByStatusOrderByCreatedAtAsc(String status);

	long countByCreatedIpAndCreatedAtAfter(String createdIp, Instant after);

	Optional<SiteOrder> findFirstByCustomerPhoneAndStatusAndExpiresAtAfterOrderByCreatedAtDesc(String customerPhone,
			String status, Instant after);
}
