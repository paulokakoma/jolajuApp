package com.jolaju.backend.finance.dto;

import com.jolaju.backend.finance.MovementType;

import jakarta.validation.constraints.Size;

public record FinanceCategoryUpdateRequest(@Size(max = 80) String name, MovementType type, Boolean active) {}
