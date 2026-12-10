package com.jolaju.backend.finance.dto;
import java.math.BigDecimal; import java.time.LocalDate; import java.util.UUID;
import com.jolaju.backend.finance.PayableRecurrence; import com.jolaju.backend.finance.PayableType;
import jakarta.validation.constraints.*; 
public record PayableRequest(@NotBlank @Size(max=120) String name, @NotBlank @Size(max=120) String payee,
		@NotNull UUID categoryId, @NotNull PayableType payableType,
		@NotNull @DecimalMin("0.01") BigDecimal estimatedAmount, @DecimalMin("0.01") BigDecimal fixedAmount,
		@NotNull @Min(1) @Max(31) Integer dueDay, @Min(1) @Max(31) Integer alertDay, @Min(0) @Max(60) Integer alertDaysBefore,
		@NotNull PayableRecurrence recurrence, @NotNull LocalDate startDate, LocalDate endDate,
		UUID responsibleId, @Size(max=500) String notes) {}
