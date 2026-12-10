package com.jolaju.backend.sync;

import java.util.List;
import java.util.Optional;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface UserDeviceRepository extends JpaRepository<UserDevice, UUID> {

	Optional<UserDevice> findByDeviceId(String deviceId);

	List<UserDevice> findByUserIdAndActiveTrue(UUID userId);
}
