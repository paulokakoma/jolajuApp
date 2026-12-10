package com.jolaju.backend.sync;

import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface SyncEventResultRepository extends JpaRepository<SyncEventResult, UUID> {
}
