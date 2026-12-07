package com.jolaju.backend.client.dto;

import com.jolaju.backend.client.ClientStatus;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record UpdateClientStatusRequest(
		@NotNull ClientStatus status,
		@Size(max = 300) String reason) {
}
