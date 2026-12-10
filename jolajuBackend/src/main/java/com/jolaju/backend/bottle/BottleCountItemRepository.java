package com.jolaju.backend.bottle;

import java.util.List;
import java.util.UUID;

import org.springframework.data.jpa.repository.JpaRepository;

public interface BottleCountItemRepository extends JpaRepository<BottleCountItem, UUID> {
	List<BottleCountItem> findByCount_Id(UUID countId);
}
