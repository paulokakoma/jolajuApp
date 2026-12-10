package com.jolaju.backend.finance;
import java.util.Optional; import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
public interface FinanceCategoryRepository extends JpaRepository<FinanceCategory, UUID> {
	Optional<FinanceCategory> findByNameIgnoreCaseAndType(String name, MovementType type);
}
