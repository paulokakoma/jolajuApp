package com.jolaju.backend.event;

import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface OperationalEventRepository extends JpaRepository<OperationalEvent, UUID> {

}
