package com.jolaju.backend.client.dto;

import java.time.Instant;
import java.util.UUID;

import com.jolaju.backend.client.Client;
import com.jolaju.backend.client.ClientSource;
import com.jolaju.backend.client.ClientStatus;
import com.jolaju.backend.client.ResidenceType;

public record ClientResponse(
		UUID id,
		String code,
		String name,
		String phone,
		String phoneRaw,
		String block,
		ResidenceType residenceType,
		String building,
		String apartment,
		String locationReference,
		String notes,
		ClientStatus status,
		ClientSource source,
		UUID campaignId,
		UUID registeredBy,
		boolean consentOperational,
		boolean consentMarketing,
		String consentVersion,
		Instant inactiveAt,
		Instant createdAt,
		Instant updatedAt,
		String customerType,
		Instant deletedAt) {

	public static ClientResponse from(Client client) {
		return new ClientResponse(
				client.getId(),
				client.getCode(),
				client.getName(),
				client.getPhone(),
				client.getPhoneRaw(),
				client.getBlock(),
				client.getResidenceType(),
				client.getBuilding(),
				client.getApartment(),
				client.getLocationReference(),
				client.getNotes(),
				client.getStatus(),
				client.getSource(),
				client.getCampaignId(),
				client.getRegisteredBy(),
				client.isConsentOperational(),
				client.isConsentMarketing(),
				client.getConsentVersion(),
				client.getInactiveAt(),
				client.getCreatedAt(),
				client.getUpdatedAt(),
				client.getCustomerType(),
				client.getDeletedAt());
	}

}
