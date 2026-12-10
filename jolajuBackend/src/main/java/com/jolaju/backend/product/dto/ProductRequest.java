package com.jolaju.backend.product.dto;
import java.math.BigDecimal;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
public record ProductRequest(@NotBlank @Size(max=120) String name, @Size(max=60) String sizeLabel,
		@NotNull @DecimalMin("0.01") BigDecimal unitPrice, Boolean active) {}
