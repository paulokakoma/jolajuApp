package com.jolaju.backend.finance.dto;
import java.time.Instant; import java.util.UUID;
import com.jolaju.backend.finance.FinanceCategory; import com.jolaju.backend.finance.MovementType;
public record FinanceCategoryResponse(UUID id, String name, MovementType type, boolean active, Instant createdAt, Instant updatedAt) {
	public static FinanceCategoryResponse from(FinanceCategory c){ return new FinanceCategoryResponse(c.getId(), c.getName(), c.getType(), c.isActive(), c.getCreatedAt(), c.getUpdatedAt()); }
}
