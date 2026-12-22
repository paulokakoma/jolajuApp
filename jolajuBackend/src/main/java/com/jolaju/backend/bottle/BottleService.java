package com.jolaju.backend.bottle;

import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

import com.jolaju.backend.bottle.dto.BottleBalanceResponse;
import com.jolaju.backend.bottle.dto.BottleCountRequest;
import com.jolaju.backend.bottle.dto.BottleCountResponse;
import com.jolaju.backend.bottle.dto.BottleMoveRequest;
import com.jolaju.backend.bottle.dto.BottleMoveResult;
import com.jolaju.backend.bottle.dto.BottleMovementResponse;
import com.jolaju.backend.bottle.dto.BottleOccurrenceResponse;
import com.jolaju.backend.bottle.dto.BottleResponse;
import com.jolaju.backend.bottle.dto.BottleUpdateRequest;
import com.jolaju.backend.bottle.dto.BottleTypeRequest;
import com.jolaju.backend.bottle.dto.BottleTypeResponse;
import com.jolaju.backend.bottle.dto.CollectUnidentifiedRequest;
import com.jolaju.backend.bottle.dto.StockEntryRequest;
import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.common.api.PageResponse;
import com.jolaju.backend.event.EventRecorder;
import com.jolaju.backend.security.AuthenticatedUser;
import com.jolaju.backend.sequence.CodeSequenceService;
import com.jolaju.backend.sync.SyncChangeRecorder;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

@Service
public class BottleService {

	private static final Set<BottleMovementType> ALLOWED = Set.of(
			BottleMovementType.STOCK_ENTRY,
			BottleMovementType.LOAD_TO_COURIER,
			BottleMovementType.DELIVER_TO_CLIENT,
			BottleMovementType.COLLECT_EMPTY,
			BottleMovementType.COLLECT_FULL,
			BottleMovementType.RETURN_TO_WAREHOUSE,
			BottleMovementType.REFILL,
			BottleMovementType.DAMAGE_REPORTED,
			BottleMovementType.DAMAGE_APPROVED,
			BottleMovementType.LOSS_APPROVED,
			BottleMovementType.REPAIRED,
			BottleMovementType.ADJUSTMENT,
			BottleMovementType.REVERSAL);

	private final BottleTypeRepository typeRepository;
	private final BottleRepository bottleRepository;
	private final BottleMovementRepository movementRepository;
	private final BottleOccurrenceRepository occurrenceRepository;
	private final BottleCountRepository countRepository;
	private final BottleCountItemRepository countItemRepository;
	private final CodeSequenceService codeSequenceService;
	private final EventRecorder eventRecorder;
	private final SyncChangeRecorder changeRecorder;

	public BottleService(BottleTypeRepository typeRepository, BottleRepository bottleRepository,
			BottleMovementRepository movementRepository, BottleOccurrenceRepository occurrenceRepository,
			BottleCountRepository countRepository, BottleCountItemRepository countItemRepository,
			CodeSequenceService codeSequenceService, EventRecorder eventRecorder,
			SyncChangeRecorder changeRecorder, com.jolaju.backend.client.ClientRepository clientRepository) {
		this.typeRepository = typeRepository;
		this.bottleRepository = bottleRepository;
		this.movementRepository = movementRepository;
		this.occurrenceRepository = occurrenceRepository;
		this.countRepository = countRepository;
		this.countItemRepository = countItemRepository;
		this.codeSequenceService = codeSequenceService;
		this.eventRecorder = eventRecorder;
		this.changeRecorder = changeRecorder;
		this.clientRepository = clientRepository;
	}

	private final com.jolaju.backend.client.ClientRepository clientRepository;

	@Transactional
	public BottleTypeResponse createType(BottleTypeRequest request) {
		String name = request.name().trim();
		if (typeRepository.existsByNameIgnoreCase(name)) {
			throw ApiException.conflict("BOTTLE_TYPE_EXISTS", "Já existe um tipo de garrafão com este nome.");
		}
		BottleType type = new BottleType(UUID.randomUUID(), name, request.capacityLiters(),
				request.active() == null || request.active(), Instant.now());
		typeRepository.save(type);
		return BottleTypeResponse.from(type);
	}

	@Transactional
	public BottleTypeResponse updateType(UUID id, BottleTypeRequest request) {
		BottleType type = typeRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("BOTTLE_TYPE_NOT_FOUND", "Tipo de garrafão não encontrado."));
		String name = request.name().trim();
		typeRepository.findByNameIgnoreCase(name).filter(other -> !other.getId().equals(id)).ifPresent(other -> {
			throw ApiException.conflict("BOTTLE_TYPE_EXISTS", "Já existe um tipo de garrafão com este nome.");
		});
		type.update(name, request.capacityLiters(), request.active() == null || request.active(), Instant.now());
		return BottleTypeResponse.from(typeRepository.save(type));
	}

	@Transactional(readOnly = true)
	public List<BottleTypeResponse> listTypes() {
		return typeRepository.findAll().stream().map(BottleTypeResponse::from).toList();
	}

	@Transactional(readOnly = true)
	public PageResponse<BottleResponse> listBottles(HolderType holderType, UUID holderId, String code,
			Pageable pageable) {
		org.springframework.data.jpa.domain.Specification<Bottle> spec =
				(root, query, cb) -> cb.isNull(root.get("deletedAt"));
		if (holderType != null) {
			spec = spec.and((root, query, cb) -> cb.equal(root.get("holderType"), holderType));
		}
		if (holderId != null) {
			spec = spec.and((root, query, cb) -> cb.equal(root.get("holderId"), holderId));
		}
		if (code != null && !code.isBlank()) {
			String normalized = code.trim().toUpperCase(java.util.Locale.ROOT);
			spec = spec.and((root, query, cb) -> cb.equal(cb.upper(root.get("code")), normalized));
		}
		Page<BottleResponse> page = bottleRepository.findAll(spec, pageable).map(BottleResponse::from);
		return PageResponse.from(page);
	}

	@Transactional(readOnly = true)
	public BottleResponse getBottle(UUID id) {
		return BottleResponse.from(findBottle(id));
	}

	@Transactional(readOnly = true)
	public PageResponse<BottleMovementResponse> listMovements(UUID bottleId, Pageable pageable) {
		findBottle(bottleId);
		Page<BottleMovementResponse> page = movementRepository.findByBottle_IdOrderByOccurredAtDesc(bottleId, pageable)
				.map(BottleMovementResponse::from);
		return PageResponse.from(page);
	}

	@Transactional(readOnly = true)
	public List<BottleBalanceResponse> balances() {
		List<BottleBalanceResponse> result = new ArrayList<>();
		for (Object[] row : bottleRepository.summarizeBalances()) {
			result.add(new BottleBalanceResponse((BottleState) row[0], (HolderType) row[1], (UUID) row[2],
					(UUID) row[3], (String) row[4], (Long) row[5]));
		}
		return result;
	}

	@Transactional
	public List<BottleResponse> stockEntry(StockEntryRequest request, AuthenticatedUser actor, String deviceId) {
		BottleType type = findType(request.bottleTypeId());
		if (!type.isActive()) {
			throw ApiException.badRequest("BOTTLE_TYPE_INACTIVE", "O tipo de garrafão está inativo.");
		}
		if (request.physicalState() == BottleState.EXTRAVIADO) {
			throw ApiException.badRequest("INVALID_STATE", "Não é possível dar entrada de stock como extraviado.");
		}
		Instant now = Instant.now();
		UUID correlationId = UUID.randomUUID();
		UUID eventId = recordEvent("BOTTLE_STOCK_ENTRY", "BOTTLE_TYPE", type.getId(), actor, deviceId,
				Map.of("bottleTypeId", type.getId(), "quantity", request.quantity(), "state", request.physicalState(),
						"reason", safe(request.reason()), "correlationId", correlationId.toString()), correlationId);

		List<BottleResponse> created = new ArrayList<>();
		for (int i = 0; i < request.quantity(); i++) {
			Bottle bottle = new Bottle(UUID.randomUUID(), codeSequenceService.nextBottleCode(), type,
					request.physicalState(), HolderType.ARMAZEM, null, defaultCondition(request.physicalState()), false, now);
			bottleRepository.save(bottle);
			createMovement(bottle, eventId, BottleMovementType.STOCK_ENTRY,
					request.physicalState(), HolderType.ARMAZEM, null,
					request.physicalState(), HolderType.ARMAZEM, null,
					actor, deviceId, request.reason(), request.notes(), now, correlationId);
			created.add(BottleResponse.from(bottle));
		}
		for (BottleResponse bottle : created) {
			changeRecorder.record("BOTTLE", bottle.id(), "CREATED", bottle, actorId(actor), deviceId);
		}
		return created;
	}

	@Transactional
	public BottleMoveResult move(BottleMoveRequest request, AuthenticatedUser actor, String deviceId) {
		validateMoveRequest(request);
		Instant now = Instant.now();
		UUID correlationId = request.correlationId() == null ? UUID.randomUUID() : request.correlationId();
		List<BottleMovementResponse> movements = new ArrayList<>();
		List<Bottle> bottles = loadBottlesForUpdate(request.bottleIds());

		UUID eventId = recordEvent("BOTTLE_MOVED", "BOTTLE", bottles.get(0).getId(), actor, deviceId,
				buildMovePayload(request, correlationId, bottles), correlationId);

		for (Bottle bottle : bottles) {
			assertOrigin(bottle, request.movementType());
			assertTransitionAllowed(request.movementType(), bottle, request.toState(), request.toHolderType(), request.toHolderId());
			BottleCondition newCondition = conditionFor(request.toState(), bottle.getCondition());
			BottleMovement movement = createMovement(bottle, eventId, request.movementType(),
					bottle.getPhysicalState(), bottle.getHolderType(), bottle.getHolderId(),
					request.toState(), request.toHolderType(), request.toHolderId(),
					actor, deviceId, request.reason(), request.notes(), now, correlationId);
			// Sai de um cliente (recolha): fica registado quem o teve por último.
			if (bottle.getHolderType() == HolderType.CLIENTE && bottle.getHolderId() != null
					&& request.toHolderType() != HolderType.CLIENTE) {
				UUID clientId = bottle.getHolderId();
				String name = clientRepository.findById(clientId)
						.map(com.jolaju.backend.client.Client::getName).orElse(null);
				bottle.returnedFrom(clientId, name, now);
			}
			bottle.apply(request.toState(), request.toHolderType(), request.toHolderId(), newCondition, now);
			bottleRepository.save(bottle);
			changeRecorder.record("BOTTLE", bottle.getId(), "UPDATED", BottleResponse.from(bottle),
					actorId(actor), deviceId);
			movements.add(BottleMovementResponse.from(movement));
		}
		return new BottleMoveResult(eventId, correlationId, movements);
	}

	@Transactional
	public BottleOccurrenceResponse collectUnidentified(CollectUnidentifiedRequest request, AuthenticatedUser actor, String deviceId) {
		BottleType type = findType(request.bottleTypeId());
		validateHolder(request.toHolderType(), request.toHolderId());
		validateHolder(request.fromHolderType(), request.fromHolderId());
		Instant now = Instant.now();
		UUID correlationId = request.correlationId() == null ? UUID.randomUUID() : request.correlationId();
		Bottle bottle = new Bottle(UUID.randomUUID(), codeSequenceService.nextProvisionalBottleCode(), type,
				BottleState.VAZIO, request.toHolderType(), request.toHolderId(), BottleCondition.BOM, true, now);
		bottleRepository.save(bottle);

		UUID eventId = recordEvent("BOTTLE_UNIDENTIFIED_COLLECTED", "BOTTLE", bottle.getId(), actor, deviceId,
				Map.of("bottleId", bottle.getId(), "code", bottle.getCode(), "fromHolderType", request.fromHolderType(),
						"fromHolderId", safeUuid(request.fromHolderId()), "toHolderType", request.toHolderType(),
						"toHolderId", safeUuid(request.toHolderId()), "correlationId", correlationId.toString()), correlationId);

		createMovement(bottle, eventId, BottleMovementType.COLLECT_EMPTY,
				BottleState.VAZIO, request.fromHolderType(), request.fromHolderId(),
				BottleState.VAZIO, request.toHolderType(), request.toHolderId(),
				actor, deviceId, "Recolha de garrafão sem código", request.notes(), now, correlationId);

		BottleOccurrence occurrence = new BottleOccurrence(UUID.randomUUID(), bottle.getId(),
				BottleOccurrenceType.GARRAFAO_NAO_IDENTIFICADO,
				"Garrafão recolhido sem código identificável. Código provisório: " + bottle.getCode(),
				actor == null ? null : actor.id(), now);
		occurrenceRepository.save(occurrence);
		changeRecorder.record("BOTTLE", bottle.getId(), "CREATED", BottleResponse.from(bottle),
				actorId(actor), deviceId);
		return BottleOccurrenceResponse.from(occurrence);
	}

	@Transactional
	public BottleMovementResponse reverseMovement(UUID movementId, String reason, AuthenticatedUser actor, String deviceId) {
		if (!StringUtils.hasText(reason)) {
			throw ApiException.badRequest("REASON_REQUIRED", "A justificação do estorno é obrigatória.");
		}
		BottleMovement original = movementRepository.findById(movementId)
				.orElseThrow(() -> ApiException.notFound("MOVEMENT_NOT_FOUND", "Movimento não encontrado."));
		if (original.getReversedByMovementId() != null || original.getMovementType() == BottleMovementType.REVERSAL) {
			throw ApiException.conflict("MOVEMENT_ALREADY_REVERSED", "O movimento já foi estornado.");
		}
		Bottle bottle = findBottle(original.getBottle().getId());
		// só permite estorno se o estado atual corresponde ao destino do movimento original
		if (bottle.getPhysicalState() != original.getToState() || bottle.getHolderType() != original.getToHolderType()
				|| !sameId(bottle.getHolderId(), original.getToHolderId())) {
			throw ApiException.conflict("BOTTLE_STATE_CHANGED",
					"O garrafão já não está no estado resultante deste movimento. Estorne os movimentos seguintes primeiro.");
		}
		Instant now = Instant.now();
		UUID correlationId = UUID.randomUUID();
		UUID eventId = recordEvent("BOTTLE_MOVEMENT_REVERSED", "BOTTLE", bottle.getId(), actor, deviceId,
				Map.of("originalMovementId", original.getId(), "bottleId", bottle.getId(), "reason", reason,
						"correlationId", correlationId.toString()), correlationId);

		BottleMovement reversal = createMovement(bottle, eventId, BottleMovementType.REVERSAL,
				original.getToState(), original.getToHolderType(), original.getToHolderId(),
				original.getFromState(), original.getFromHolderType(), original.getFromHolderId(),
				actor, deviceId, reason, "Estorno do movimento " + original.getId(), now, correlationId);
		bottle.apply(original.getFromState(), original.getFromHolderType(), original.getFromHolderId(),
				conditionFor(original.getFromState(), bottle.getCondition()), now);
		bottleRepository.save(bottle);
		// marca original como estornado via update simples (campo imutável na entidade mas precisamos do link) - usamos reflection-free approach: store via native not needed; keep link in payload/event. Instead set by saving a new reference is impossible on @Immutable.
		// Para manter imutabilidade e simplicidade, o link fica no evento de estorno; consultas usam event/movement type.
		return BottleMovementResponse.from(reversal);
	}

	@Transactional(readOnly = true)
	public List<BottleOccurrenceResponse> listOccurrences(BottleOccurrenceStatus status) {
		List<BottleOccurrence> occurrences = status == null
				? occurrenceRepository.findAll().stream().sorted((a, b) -> b.getCreatedAt().compareTo(a.getCreatedAt())).toList()
				: occurrenceRepository.findByStatusOrderByCreatedAtDesc(status);
		return occurrences.stream().map(BottleOccurrenceResponse::from).toList();
	}

	@Transactional
	public BottleOccurrenceResponse resolveOccurrence(UUID id, String notes, AuthenticatedUser actor) {
		BottleOccurrence occurrence = occurrenceRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("OCCURRENCE_NOT_FOUND", "Ocorrência não encontrada."));
		if (occurrence.getStatus() == BottleOccurrenceStatus.RESOLVIDA) {
			throw ApiException.conflict("OCCURRENCE_ALREADY_RESOLVED", "A ocorrência já está resolvida.");
		}
		occurrence.resolve(actor == null ? null : actor.id(), notes, Instant.now());
		return BottleOccurrenceResponse.from(occurrenceRepository.save(occurrence));
	}

	@Transactional
	public BottleCountResponse createCount(BottleCountRequest request, AuthenticatedUser actor) {
		validateHolder(request.locationType(), request.locationId());
		Instant now = Instant.now();
		BottleCount count = new BottleCount(UUID.randomUUID(), request.locationType(), request.locationId(),
				trimToNull(request.notes()), actor == null ? null : actor.id(), now);
		countRepository.save(count);
		List<BottleCountResponse.Item> items = new ArrayList<>();
		for (BottleCountRequest.Item item : request.items()) {
			BottleType type = findType(item.bottleTypeId());
			long system = bottleRepository.countForLocation(type, item.physicalState(), request.locationType(), request.locationId());
			BottleCountItem countItem = new BottleCountItem(UUID.randomUUID(), count, type, item.physicalState(),
					item.countedQuantity(), (int) system);
			countItemRepository.save(countItem);
			items.add(new BottleCountResponse.Item(type.getId(), type.getName(), item.physicalState().name(),
					countItem.getCountedQuantity(), countItem.getSystemQuantity(), countItem.getDifferenceQuantity()));
			if (countItem.getDifferenceQuantity() != 0) {
				BottleOccurrence occurrence = new BottleOccurrence(UUID.randomUUID(), null,
						BottleOccurrenceType.DIVERGENCIA_CONTAGEM,
						"Divergência na contagem " + count.getId() + ": " + type.getName() + " " + item.physicalState()
								+ " sistema=" + system + " contado=" + item.countedQuantity(),
						actor == null ? null : actor.id(), now);
				occurrenceRepository.save(occurrence);
			}
		}
		count.close(actor == null ? null : actor.id(), now);
		countRepository.save(count);
		return BottleCountResponse.from(count, items);
	}

	private BottleType findType(UUID id) {
		return typeRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("BOTTLE_TYPE_NOT_FOUND", "Tipo de garrafão não encontrado."));
	}

	@Transactional
	public BottleResponse updateBottle(UUID id, BottleUpdateRequest request, AuthenticatedUser actor,
			String deviceId) {
		Bottle bottle = findAlive(id);
		String code = request.code() == null || request.code().isBlank() ? bottle.getCode()
				: request.code().trim().toUpperCase(java.util.Locale.ROOT);
		if (bottleRepository.existsByCodeIgnoreCaseAndDeletedAtIsNullAndIdNot(code, id)) {
			throw ApiException.conflict("BOTTLE_CODE_TAKEN", "Já existe outro garrafão com este código.");
		}
		BottleType type = request.bottleTypeId() == null ? bottle.getBottleType() : findType(request.bottleTypeId());
		BottleCondition condition = request.condition() == null ? bottle.getCondition() : request.condition();
		Instant now = Instant.now();
		bottle.update(code, type, condition, now);
		bottleRepository.save(bottle);
		java.util.Map<String, Object> payload = new java.util.LinkedHashMap<>();
		payload.put("bottleId", id);
		payload.put("code", code);
		payload.put("condition", condition);
		eventRecorder.record("BOTTLE_UPDATED", "BOTTLE", id, actor, deviceId, payload);
		return BottleResponse.from(bottle);
	}

	@Transactional
	public void deleteBottle(UUID id, AuthenticatedUser actor, String deviceId) {
		Bottle bottle = findAlive(id);
		bottle.delete(Instant.now());
		bottleRepository.save(bottle);
		eventRecorder.record("BOTTLE_DELETED", "BOTTLE", id, actor, deviceId,
				java.util.Map.of("bottleId", id, "code", bottle.getCode()));
	}

	private Bottle findAlive(UUID id) {
		Bottle bottle = findBottle(id);
		if (bottle.getDeletedAt() != null) {
			throw ApiException.notFound("BOTTLE_NOT_FOUND", "Garrafão não encontrado.");
		}
		return bottle;
	}

	private Bottle findBottle(UUID id) {
		return bottleRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("BOTTLE_NOT_FOUND", "Garrafão não encontrado."));
	}

	private List<Bottle> loadBottlesForUpdate(List<UUID> ids) {
		List<Bottle> bottles = new ArrayList<>();
		for (UUID id : ids) {
			Bottle bottle = findBottle(id);
			bottles.add(bottle);
		}
		return bottles;
	}

	private void validateMoveRequest(BottleMoveRequest request) {
		if (!ALLOWED.contains(request.movementType())) {
			throw ApiException.badRequest("INVALID_MOVEMENT_TYPE", "Tipo de movimento inválido.");
		}
		validateHolder(request.toHolderType(), request.toHolderId());
		if (request.movementType() == BottleMovementType.ADJUSTMENT && !StringUtils.hasText(request.reason())) {
			throw ApiException.badRequest("REASON_REQUIRED", "Ajustes exigem motivo.");
		}
		if ((request.movementType() == BottleMovementType.DAMAGE_APPROVED
				|| request.movementType() == BottleMovementType.LOSS_APPROVED
				|| request.movementType() == BottleMovementType.DAMAGE_REPORTED) && !StringUtils.hasText(request.reason())) {
			throw ApiException.badRequest("REASON_REQUIRED", "Dano/perda exige motivo.");
		}
	}

	private void validateHolder(HolderType holderType, UUID holderId) {
		if ((holderType == HolderType.CLIENTE || holderType == HolderType.ENTREGADOR) && holderId == null) {
			throw ApiException.badRequest("HOLDER_ID_REQUIRED", "O detentor é obrigatório para " + holderType + ".");
		}
		if ((holderType == HolderType.ARMAZEM || holderType == HolderType.NENHUM) && holderId != null) {
			// tolerar, mas normalizar não é possível aqui; apenas aceitar
		}
		if (holderType == HolderType.NENHUM && holderId != null) {
			throw ApiException.badRequest("INVALID_HOLDER", "Detentor NENHUM não deve ter identificador.");
		}
	}

	private void assertOrigin(Bottle bottle, BottleMovementType type) {
		if (!bottle.isActive()) {
			throw ApiException.conflict("BOTTLE_INACTIVE", "O garrafão " + bottle.getCode() + " está inativo.");
		}
		// Origem é sempre o estado atual; a validação de transição cobre o resto.
		if (type == BottleMovementType.REVERSAL) {
			throw ApiException.badRequest("INVALID_MOVEMENT_TYPE", "Use o endpoint de estorno.");
		}
	}

	private void assertTransitionAllowed(BottleMovementType type, Bottle bottle, BottleState toState,
			HolderType toHolderType, UUID toHolderId) {
		if (bottle.getPhysicalState() == toState && bottle.getHolderType() == toHolderType
				&& sameId(bottle.getHolderId(), toHolderId)) {
			throw ApiException.badRequest("SAME_STATE", "Origem e destino são iguais para o garrafão " + bottle.getCode() + ".");
		}
		boolean ok = switch (type) {
			case LOAD_TO_COURIER -> bottle.getPhysicalState() == BottleState.CHEIO && bottle.getHolderType() == HolderType.ARMAZEM
					&& toState == BottleState.CHEIO && toHolderType == HolderType.ENTREGADOR;
			// O entregador é externo: o garrafão cheio sai do armazém direto para
			// o cliente (o ENTREGADOR fica só para dados antigos).
			case DELIVER_TO_CLIENT -> bottle.getPhysicalState() == BottleState.CHEIO
					&& (bottle.getHolderType() == HolderType.ARMAZEM || bottle.getHolderType() == HolderType.ENTREGADOR)
					&& toState == BottleState.CHEIO && toHolderType == HolderType.CLIENTE;
			// No sistema o garrafão do cliente ainda está CHEIO (foi entregue
			// cheio); na recolha já vem vazio.
			case COLLECT_EMPTY -> (bottle.getPhysicalState() == BottleState.VAZIO || bottle.getPhysicalState() == BottleState.CHEIO)
					&& bottle.getHolderType() == HolderType.CLIENTE
					&& toState == BottleState.VAZIO && (toHolderType == HolderType.ENTREGADOR || toHolderType == HolderType.ARMAZEM);
			case COLLECT_FULL -> bottle.getPhysicalState() == BottleState.CHEIO && bottle.getHolderType() == HolderType.CLIENTE
					&& toState == BottleState.CHEIO && (toHolderType == HolderType.ENTREGADOR || toHolderType == HolderType.ARMAZEM);
			case RETURN_TO_WAREHOUSE -> bottle.getHolderType() == HolderType.ENTREGADOR && toHolderType == HolderType.ARMAZEM
					&& bottle.getPhysicalState() == toState;
			case REFILL -> bottle.getPhysicalState() == BottleState.VAZIO && bottle.getHolderType() == HolderType.ARMAZEM
					&& toState == BottleState.CHEIO && toHolderType == HolderType.ARMAZEM;
			case DAMAGE_REPORTED, DAMAGE_APPROVED -> toState == BottleState.DANIFICADO;
			case LOSS_APPROVED -> toState == BottleState.EXTRAVIADO && toHolderType == HolderType.NENHUM;
			case REPAIRED -> bottle.getPhysicalState() == BottleState.DANIFICADO
					&& (toState == BottleState.VAZIO || toState == BottleState.CHEIO) && toHolderType == HolderType.ARMAZEM;
			case ADJUSTMENT -> true;
			case STOCK_ENTRY, REVERSAL -> false;
		};
		if (!ok) {
			throw ApiException.conflict("INVALID_TRANSITION",
					"Transição inválida para garrafão " + bottle.getCode() + ": " + bottle.getPhysicalState() + "/"
							+ bottle.getHolderType() + " -> " + toState + "/" + toHolderType + " (" + type + ").");
		}
	}

	private BottleMovement createMovement(Bottle bottle, UUID eventId, BottleMovementType movementType,
			BottleState fromState, HolderType fromHolderType, UUID fromHolderId,
			BottleState toState, HolderType toHolderType, UUID toHolderId,
			AuthenticatedUser actor, String deviceId, String reason, String notes,
			Instant now, UUID correlationId) {
		BottleMovement movement = new BottleMovement(UUID.randomUUID(), bottle, eventId, movementType,
				fromState, fromHolderType, fromHolderId, toState, toHolderType, toHolderId,
				actor == null ? null : actor.id(), actor == null ? null : actor.roles().stream().sorted().findFirst().orElse(null),
				deviceId, trimToNull(reason), trimToNull(notes), now, now, correlationId);
		return movementRepository.save(movement);
	}

	private UUID actorId(AuthenticatedUser actor) {
		return actor == null ? null : actor.id();
	}

	private UUID recordEvent(String eventType, String aggregateType, UUID aggregateId,
			AuthenticatedUser actor, String deviceId, Map<String, Object> payload, UUID correlationId) {
		return eventRecorder.record(eventType, aggregateType, aggregateId, actor, deviceId, payload).getId();
	}

	private Map<String, Object> buildMovePayload(BottleMoveRequest request, UUID correlationId, List<Bottle> bottles) {
		Map<String, Object> payload = new LinkedHashMap<>();
		payload.put("movementType", request.movementType());
		payload.put("toState", request.toState());
		payload.put("toHolderType", request.toHolderType());
		payload.put("toHolderId", safeUuid(request.toHolderId()));
		payload.put("correlationId", correlationId.toString());
		payload.put("reason", safe(request.reason()));
		payload.put("bottleIds", bottles.stream().map(Bottle::getId).map(UUID::toString).toList());
		payload.put("bottleCodes", bottles.stream().map(Bottle::getCode).toList());
		return payload;
	}

	private BottleCondition conditionFor(BottleState state, BottleCondition current) {
		return switch (state) {
			case DANIFICADO -> BottleCondition.DANIFICADO;
			case EXTRAVIADO -> BottleCondition.INUTILIZAVEL;
			case CHEIO, VAZIO -> current == BottleCondition.DANIFICADO ? BottleCondition.BOM : current;
		};
	}

	private BottleCondition defaultCondition(BottleState state) {
		return switch (state) {
			case DANIFICADO -> BottleCondition.DANIFICADO;
			case EXTRAVIADO -> BottleCondition.INUTILIZAVEL;
			case CHEIO, VAZIO -> BottleCondition.BOM;
		};
	}

	private boolean sameId(UUID a, UUID b) {
		if (a == null && b == null) {
			return true;
		}
		if (a == null || b == null) {
			return false;
		}
		return a.equals(b);
	}

	private String trimToNull(String value) {
		return StringUtils.hasText(value) ? value.trim() : null;
	}

	private String safe(String value) {
		return value == null ? "" : value;
	}

	private String safeUuid(UUID value) {
		return value == null ? null : value.toString();
	}
}
