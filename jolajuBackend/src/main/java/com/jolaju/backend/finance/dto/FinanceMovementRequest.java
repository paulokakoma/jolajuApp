package com.jolaju.backend.finance.dto;
import java.math.BigDecimal; import java.time.Instant; import java.util.UUID;
import com.jolaju.backend.finance.MovementType; import com.jolaju.backend.finance.PaymentMethod;
import jakarta.validation.constraints.DecimalMin; import jakarta.validation.constraints.NotBlank; import jakarta.validation.constraints.NotNull; import jakarta.validation.constraints.Size;
public record FinanceMovementRequest(@NotNull MovementType movementType, @NotNull @DecimalMin("0.01") BigDecimal amount,
		Instant occurredAt, @NotNull UUID categoryId, @NotBlank @Size(max=300) String description,
		@NotNull PaymentMethod paymentMethod, @Size(max=120) String reference,
		UUID clientId, UUID orderId, UUID deliveryId, UUID payableOccurrenceId, Boolean createdOffline) {}
