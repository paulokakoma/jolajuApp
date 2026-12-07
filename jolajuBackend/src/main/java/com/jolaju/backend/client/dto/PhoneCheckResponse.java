package com.jolaju.backend.client.dto;

import java.util.UUID;

public record PhoneCheckResponse(
		String normalizedPhone,
		boolean exists,
		UUID clientId,
		String clientCode,
		String clientName,
		String clientStatus) {
}
