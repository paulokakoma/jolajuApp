package com.jolaju.backend.finance.dto;

import java.math.BigDecimal;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

import com.jolaju.backend.finance.MovementType;

public record FinanceSummaryResponse(Instant from, Instant to, BigDecimal totalIn, BigDecimal totalOut,
		BigDecimal balance, List<FinanceCategoryTotal> byCategory) {

	public record FinanceCategoryTotal(UUID categoryId, String name, MovementType type, BigDecimal total) {}
}
