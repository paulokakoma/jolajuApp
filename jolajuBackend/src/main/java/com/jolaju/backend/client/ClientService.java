package com.jolaju.backend.client;

import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

import com.jolaju.backend.client.dto.ClientResponse;
import com.jolaju.backend.client.dto.CreateClientRequest;
import com.jolaju.backend.client.dto.PhoneCheckResponse;
import com.jolaju.backend.client.dto.UpdateClientStatusRequest;
import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.common.api.PageResponse;
import com.jolaju.backend.common.util.PhoneNormalizer;
import com.jolaju.backend.event.EventRecorder;
import com.jolaju.backend.security.AuthenticatedUser;
import com.jolaju.backend.sequence.CodeSequenceService;
import com.jolaju.backend.sync.SyncChangeRecorder;
import jakarta.persistence.criteria.Predicate;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

@Service
public class ClientService {

	private static final Map<ClientStatus, Set<ClientStatus>> ALLOWED_TRANSITIONS = Map.of(
			ClientStatus.PROSPECTO, Set.of(ClientStatus.INTERESSADO, ClientStatus.INATIVO),
			ClientStatus.INTERESSADO, Set.of(ClientStatus.ATIVO, ClientStatus.PROSPECTO, ClientStatus.INATIVO),
			ClientStatus.ATIVO, Set.of(ClientStatus.INATIVO),
			ClientStatus.INATIVO, Set.of(ClientStatus.ATIVO));

	private final ClientRepository repository;
	private final CodeSequenceService codeSequenceService;
	private final EventRecorder eventRecorder;
	private final SyncChangeRecorder changeRecorder;

	public ClientService(ClientRepository repository, CodeSequenceService codeSequenceService,
			EventRecorder eventRecorder, SyncChangeRecorder changeRecorder) {
		this.repository = repository;
		this.codeSequenceService = codeSequenceService;
		this.eventRecorder = eventRecorder;
		this.changeRecorder = changeRecorder;
	}

	@Transactional
	public ClientResponse create(CreateClientRequest request, AuthenticatedUser actor, String deviceId) {
		String phone = normalizePhone(request.phone());
		if (repository.existsByPhone(phone)) {
			throw ApiException.conflict("DUPLICATE_PHONE",
					"Já existe um cliente com este telefone. Confirme antes de criar um duplicado.");
		}

		validateResidence(request);
		if (!Boolean.TRUE.equals(request.consentOperational())) {
			throw ApiException.badRequest("CONSENT_REQUIRED",
					"O consentimento operacional é obrigatório para registar o cliente.");
		}

		ClientStatus status = request.status() == null ? ClientStatus.PROSPECTO : request.status();
		validateCreateStatus(status, actor);

		Instant now = Instant.now();
		Client client = new Client(
				UUID.randomUUID(),
				codeSequenceService.nextClientCode(),
				request.name().trim(),
				phone,
				request.phone().trim(),
				request.block().trim(),
				request.residenceType(),
				trimToNull(request.building()),
				trimToNull(request.apartment()),
				request.locationReference().trim(),
				trimToNull(request.notes()),
				status,
				request.source() == null ? ClientSource.API : request.source(),
				request.campaignId(),
				actor.id(),
				true,
				Boolean.TRUE.equals(request.consentMarketing()),
				trimToNull(request.consentVersion()),
				now);

		repository.save(client);

		Map<String, Object> payload = new LinkedHashMap<>();
		payload.put("clientId", client.getId());
		payload.put("code", client.getCode());
		payload.put("name", client.getName());
		payload.put("phone", client.getPhone());
		payload.put("status", client.getStatus());
		payload.put("source", client.getSource());
		payload.put("campaignId", client.getCampaignId());
		payload.put("registeredBy", client.getRegisteredBy());
		payload.put("consentOperational", client.isConsentOperational());
		payload.put("consentMarketing", client.isConsentMarketing());
		payload.put("consentVersion", client.getConsentVersion());
		eventRecorder.record("CLIENT_CREATED", "CLIENT", client.getId(), actor, deviceId, payload);
		changeRecorder.record("CLIENT", client.getId(), "CREATED", ClientResponse.from(client),
				actor.id(), deviceId);

		return ClientResponse.from(client);
	}

	@Transactional(readOnly = true)
	public PageResponse<ClientResponse> list(String query, ClientStatus status, Pageable pageable) {
		Specification<Client> specification = buildSpecification(query, status);
		Page<ClientResponse> page = repository.findAll(specification, pageable).map(ClientResponse::from);
		return PageResponse.from(page);
	}

	@Transactional(readOnly = true)
	public ClientResponse get(UUID id) {
		return ClientResponse.from(find(id));
	}

	@Transactional(readOnly = true)
	public PhoneCheckResponse checkPhone(String rawPhone) {
		String phone = normalizePhone(rawPhone);
		return repository.findByPhone(phone)
				.map(client -> new PhoneCheckResponse(phone, true, client.getId(), client.getCode(),
						client.getName(), client.getStatus().name()))
				.orElseGet(() -> new PhoneCheckResponse(phone, false, null, null, null, null));
	}

	@Transactional
	public ClientResponse changeStatus(UUID id, UpdateClientStatusRequest request, AuthenticatedUser actor,
			String deviceId) {
		Client client = find(id);
		ClientStatus oldStatus = client.getStatus();
		ClientStatus newStatus = request.status();

		if (oldStatus == newStatus) {
			throw ApiException.badRequest("SAME_STATUS", "O cliente já se encontra neste estado.");
		}
		if (!ALLOWED_TRANSITIONS.getOrDefault(oldStatus, Set.of()).contains(newStatus)) {
			throw ApiException.badRequest("INVALID_STATUS_TRANSITION",
					"Transição de estado não permitida: " + oldStatus + " -> " + newStatus + ".");
		}
		if (!actor.hasAnyRole("ADMIN", "MANAGER")) {
			boolean courierTransition = actor.hasRole("COURIER")
					&& (oldStatus == ClientStatus.PROSPECTO && newStatus == ClientStatus.INTERESSADO
							|| oldStatus == ClientStatus.INTERESSADO && newStatus == ClientStatus.PROSPECTO);
			if (!courierTransition) {
				throw ApiException.forbidden("STATUS_FORBIDDEN",
						"Apenas gestores ou administradores podem alterar este estado.");
			}
		}
		if (newStatus == ClientStatus.INATIVO && !StringUtils.hasText(request.reason())) {
			throw ApiException.badRequest("REASON_REQUIRED", "Indique o motivo da inativação.");
		}

		Instant now = Instant.now();
		client.changeStatus(newStatus, now);
		repository.save(client);

		Map<String, Object> payload = new LinkedHashMap<>();
		payload.put("clientId", client.getId());
		payload.put("from", oldStatus);
		payload.put("to", newStatus);
		payload.put("reason", trimToNull(request.reason()));
		eventRecorder.record("CLIENT_STATUS_CHANGED", "CLIENT", client.getId(), actor, deviceId, payload);
		changeRecorder.record("CLIENT", client.getId(), "UPDATED", ClientResponse.from(client),
				actor.id(), deviceId);

		return ClientResponse.from(client);
	}

	private Client find(UUID id) {
		return repository.findById(id)
				.orElseThrow(() -> ApiException.notFound("CLIENT_NOT_FOUND", "Cliente não encontrado."));
	}

	private void validateCreateStatus(ClientStatus status, AuthenticatedUser actor) {
		if (status == ClientStatus.INATIVO) {
			throw ApiException.badRequest("INVALID_INITIAL_STATUS", "Um cliente novo não pode ser criado inativo.");
		}
		if (status == ClientStatus.ATIVO && !actor.hasAnyRole("ADMIN", "MANAGER")) {
			throw ApiException.forbidden("ACTIVATION_FORBIDDEN",
					"Apenas gestores ou administradores podem ativar clientes.");
		}
	}

	private void validateResidence(CreateClientRequest request) {
		if ((request.residenceType() == ResidenceType.APARTAMENTO
				|| request.residenceType() == ResidenceType.PREDIO)
				&& !StringUtils.hasText(request.building())) {
			throw ApiException.badRequest("BUILDING_REQUIRED", "Indique o edifício.");
		}
		if (request.residenceType() == ResidenceType.APARTAMENTO
				&& !StringUtils.hasText(request.apartment())) {
			throw ApiException.badRequest("APARTMENT_REQUIRED", "Indique o apartamento.");
		}
	}

	private String normalizePhone(String rawPhone) {
		try {
			return PhoneNormalizer.normalize(rawPhone);
		}
		catch (IllegalArgumentException exception) {
			throw ApiException.badRequest("INVALID_PHONE", exception.getMessage());
		}
	}

	private Specification<Client> buildSpecification(String query, ClientStatus status) {
		return (root, criteriaQuery, criteriaBuilder) -> {
			List<Predicate> predicates = new ArrayList<>();
			if (status != null) {
				predicates.add(criteriaBuilder.equal(root.get("status"), status));
			}
			if (StringUtils.hasText(query)) {
				String term = query.trim();
				String like = "%" + term.toLowerCase() + "%";
				predicates.add(criteriaBuilder.or(
						criteriaBuilder.like(criteriaBuilder.lower(root.get("name")), like),
						criteriaBuilder.like(root.get("phone"), "%" + term + "%"),
						criteriaBuilder.like(criteriaBuilder.lower(root.get("code")), like)));
			}
			return criteriaBuilder.and(predicates.toArray(Predicate[]::new));
		};
	}

	private String trimToNull(String value) {
		return StringUtils.hasText(value) ? value.trim() : null;
	}

}
