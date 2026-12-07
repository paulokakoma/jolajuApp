package com.jolaju.backend.client.dto;

import java.util.UUID;

import com.jolaju.backend.client.ClientSource;
import com.jolaju.backend.client.ClientStatus;
import com.jolaju.backend.client.ResidenceType;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

public record CreateClientRequest(
		@NotBlank @Size(max = 120) String name,
		@NotBlank @Size(max = 40) String phone,
		@NotBlank @Size(max = 80) String block,
		@NotNull ResidenceType residenceType,
		@Size(max = 80) String building,
		@Size(max = 30) String apartment,
		@NotBlank @Size(max = 200) String locationReference,
		@Size(max = 500) String notes,
		ClientStatus status,
		ClientSource source,
		UUID campaignId,
		@NotNull Boolean consentOperational,
		Boolean consentMarketing,
		@Size(max = 40) String consentVersion) {
}
