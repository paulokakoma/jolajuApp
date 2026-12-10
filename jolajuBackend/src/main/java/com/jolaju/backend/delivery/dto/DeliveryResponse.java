package com.jolaju.backend.delivery.dto;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import com.jolaju.backend.delivery.Delivery;
import com.jolaju.backend.delivery.DeliveryStatus;

/**
 * Entrega com o contexto de que as apps precisam para a mostrar sem pedidos
 * extra: cliente (id, nome, telefone) e nome do entregador.
 */
public record DeliveryResponse(UUID id, String code, UUID orderId, UUID courierId, DeliveryStatus status,
		Instant scheduledFor, Instant startedAt, Instant completedAt, String failureReason, Instant rescheduledFor,
		String notes, Instant createdAt, Instant updatedAt, List<DeliveryItemResponse> items,
		List<DeliveryOccurrenceResponse> occurrences, UUID clientId, String clientName, String clientPhone,
		String courierName) {

	public static DeliveryResponse from(Delivery d, List<DeliveryItemResponse> items,
			List<DeliveryOccurrenceResponse> occurrences) {
		return new DeliveryResponse(d.getId(), d.getCode(), d.getOrderId(), d.getCourierId(), d.getStatus(),
				d.getScheduledFor(), d.getStartedAt(), d.getCompletedAt(), d.getFailureReason(),
				d.getRescheduledFor(), d.getNotes(), d.getCreatedAt(), d.getUpdatedAt(), items, occurrences, null, null,
				null, null);
	}

	public DeliveryResponse withContext(UUID clientId, String clientName, String clientPhone, String courierName) {
		return new DeliveryResponse(id, code, orderId, courierId, status, scheduledFor, startedAt, completedAt,
				failureReason, rescheduledFor, notes, createdAt, updatedAt, items, occurrences, clientId, clientName,
				clientPhone, courierName);
	}
}
