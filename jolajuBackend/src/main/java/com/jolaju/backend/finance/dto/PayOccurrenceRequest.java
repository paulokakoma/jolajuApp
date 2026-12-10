package com.jolaju.backend.finance.dto;
import java.math.BigDecimal; import java.time.Instant;
import com.jolaju.backend.finance.PaymentMethod;
import jakarta.validation.constraints.DecimalMin; import jakarta.validation.constraints.NotNull; import jakarta.validation.constraints.Size;
public record PayOccurrenceRequest(@NotNull @DecimalMin("0.01") BigDecimal amount, @NotNull PaymentMethod paymentMethod,
		@Size(max=120) String reference, Instant paidAt, @Size(max=300) String notes) {}
