package com.jolaju.backend.finance.dto;
import com.jolaju.backend.finance.MovementType;
import jakarta.validation.constraints.NotBlank; import jakarta.validation.constraints.NotNull; import jakarta.validation.constraints.Size;
public record FinanceCategoryRequest(@NotBlank @Size(max=80) String name, @NotNull MovementType type, Boolean active) {}
