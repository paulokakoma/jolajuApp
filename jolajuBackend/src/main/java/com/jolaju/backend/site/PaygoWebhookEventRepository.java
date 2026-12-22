package com.jolaju.backend.site;

import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface PaygoWebhookEventRepository extends JpaRepository<PaygoWebhookEvent, UUID> {
}
