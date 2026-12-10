package com.jolaju.backend.finance.dto;
import jakarta.validation.constraints.NotBlank; import jakarta.validation.constraints.Size;
public record ReverseFinanceMovementRequest(@NotBlank @Size(max=300) String reason) {}
