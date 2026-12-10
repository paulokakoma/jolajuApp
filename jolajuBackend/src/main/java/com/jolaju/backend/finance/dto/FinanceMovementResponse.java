package com.jolaju.backend.finance.dto;
import java.math.BigDecimal; import java.time.Instant; import java.util.UUID;
import com.jolaju.backend.finance.FinanceMovement; import com.jolaju.backend.finance.MovementType; import com.jolaju.backend.finance.PaymentMethod;
public record FinanceMovementResponse(UUID id, MovementType movementType, BigDecimal amount, Instant occurredAt,
		UUID categoryId, String description, PaymentMethod paymentMethod, String reference,
		UUID responsibleId, UUID clientId, UUID orderId, UUID deliveryId, UUID payableOccurrenceId,
		UUID reversedMovementId, String deviceId, boolean createdOffline, Instant createdAt) {
	public static FinanceMovementResponse from(FinanceMovement m){ return new FinanceMovementResponse(m.getId(), m.getMovementType(), m.getAmount(), m.getOccurredAt(), m.getCategoryId(), m.getDescription(), m.getPaymentMethod(), m.getReference(), m.getResponsibleId(), m.getClientId(), m.getOrderId(), m.getDeliveryId(), m.getPayableOccurrenceId(), m.getReversedMovementId(), m.getDeviceId(), m.isCreatedOffline(), m.getCreatedAt()); }
}
