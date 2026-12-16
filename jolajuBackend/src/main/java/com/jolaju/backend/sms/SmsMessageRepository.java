package com.jolaju.backend.sms;

import java.util.List;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface SmsMessageRepository extends JpaRepository<SmsMessage, UUID> {

	List<SmsMessage> findTop50ByStatusOrderByCreatedAtAsc(String status);

	List<SmsMessage> findTop100ByClientIdOrderByCreatedAtDesc(UUID clientId);

	List<SmsMessage> findTop200ByOrderByCreatedAtDesc();
}
