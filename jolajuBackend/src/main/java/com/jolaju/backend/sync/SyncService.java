package com.jolaju.backend.sync;

import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.security.AuthenticatedUser;
import com.jolaju.backend.sync.dto.SyncChangeView;
import com.jolaju.backend.sync.dto.SyncEventEnvelope;
import com.jolaju.backend.sync.dto.SyncEventResultView;
import com.jolaju.backend.sync.dto.SyncPullResponse;
import com.jolaju.backend.sync.dto.SyncPushRequest;
import com.jolaju.backend.sync.dto.SyncPushResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;
import tools.jackson.databind.ObjectMapper;

/**
 * Orquestra o protocolo de sincronização offline.
 *
 * O PostgreSQL é autoritativo. O push aplica eventos idempotentes e o pull lê
 * um change feed monotónico ({@code sync_changes}). O Redis só coordena o lock
 * por dispositivo, degradando para memória quando não está disponível.
 */
@Service
public class SyncService {

	private static final Logger log = LoggerFactory.getLogger(SyncService.class);
	private static final int MAX_PUSH_EVENTS = 100;
	private static final int MAX_PULL_LIMIT = 1000;
	private static final int DEFAULT_PULL_LIMIT = 200;
	private static final List<String> COURIER_ENTITY_TYPES = List.of("DELIVERY", "ORDER", "CLIENT");

	private final SyncEventProcessor processor;
	private final SyncResultRecorder resultRecorder;
	private final SyncChangeRepository changeRepository;
	private final SyncCursorRepository cursorRepository;
	private final DeviceRegistryService deviceRegistry;
	private final SyncDeviceLock deviceLock;
	private final ObjectMapper objectMapper;
	private final com.jolaju.backend.delivery.DeliveryAssignmentService assignment;
	private final com.jolaju.backend.subscription.SubscriptionService subscriptionsAdvance;

	public SyncService(SyncEventProcessor processor, SyncResultRecorder resultRecorder,
			SyncChangeRepository changeRepository, SyncCursorRepository cursorRepository,
			DeviceRegistryService deviceRegistry, SyncDeviceLock deviceLock, ObjectMapper objectMapper,
			com.jolaju.backend.delivery.DeliveryAssignmentService assignment,
			com.jolaju.backend.subscription.SubscriptionService subscriptionsAdvance) {
		this.assignment = assignment;
		this.subscriptionsAdvance = subscriptionsAdvance;
		this.processor = processor;
		this.resultRecorder = resultRecorder;
		this.changeRepository = changeRepository;
		this.cursorRepository = cursorRepository;
		this.deviceRegistry = deviceRegistry;
		this.deviceLock = deviceLock;
		this.objectMapper = objectMapper;
	}

	public SyncPushResponse push(String headerDeviceId, SyncPushRequest request, AuthenticatedUser actor) {
		String deviceId = requireDevice(headerDeviceId);
		if (request == null || request.events() == null || request.events().isEmpty()) {
			throw ApiException.badRequest("EVENTS_REQUIRED", "O lote de sincronização não contém eventos.");
		}
		if (request.events().size() > MAX_PUSH_EVENTS) {
			throw ApiException.badRequest("PUSH_LIMIT_EXCEEDED",
					"O lote excede o máximo de " + MAX_PUSH_EVENTS + " eventos.");
		}
		if (StringUtils.hasText(request.deviceId()) && !deviceId.equals(request.deviceId().trim())) {
			throw ApiException.badRequest("DEVICE_MISMATCH",
					"O device_id do envelope não corresponde ao cabeçalho X-Device-Id.");
		}

		SyncEventEnvelope first = request.events().get(0);
		deviceRegistry.ensureBound(deviceId, null, first.appVersion(), actor);

		String lockHandle = deviceLock.acquire(deviceId);
		if (lockHandle == null) {
			throw ApiException.conflict("SYNC_IN_PROGRESS",
					"Já existe uma sincronização em curso para este dispositivo.");
		}
		List<SyncEventResultView> results = new ArrayList<>(request.events().size());
		try {
			for (SyncEventEnvelope event : request.events()) {
				results.add(processOne(deviceId, event, actor));
			}
			touchPush(deviceId, actor);
		}
		finally {
			deviceLock.release(deviceId, lockHandle);
		}
		// Entregas novas (ou de um entregador apagado) seguem logo para o entregador.
		try {
			subscriptionsAdvance.advanceAll();
		}
		catch (RuntimeException exception) {
			log.warn("Avanço das subscrições falhou: {}", exception.getMessage());
		}
		try {
			assignment.assignPending();
		}
		catch (RuntimeException exception) {
			log.warn("Atribuição automática falhou: {}", exception.getMessage());
		}
		return new SyncPushResponse(Instant.now(), results);
	}

	@Transactional
	public SyncPullResponse pull(String headerDeviceId, Long cursor, Integer limit, AuthenticatedUser actor) {
		String deviceId = requireDevice(headerDeviceId);
		long requested = cursor == null ? 0L : Math.max(0L, cursor);
		// Cursor à frente do último registo: veio de outro servidor (ex.: o
		// Render, antes da Fly.io) ou de uma base reposta. Recomeça do início
		// para o aparelho receber tudo o que este servidor tem.
		long last = changeRepository.findTopByOrderByServerSequenceDesc()
				.map(SyncChange::getServerSequence).orElse(0L);
		final long from = requested > last ? 0L : requested;
		int size = limit == null ? DEFAULT_PULL_LIMIT : Math.max(1, Math.min(limit, MAX_PULL_LIMIT));
		deviceRegistry.ensureBound(deviceId, null, null, actor);

		PageRequest request = PageRequest.of(0, size + 1, Sort.by(Sort.Direction.ASC, "serverSequence"));
		// Entregadores só recebem o que precisam para trabalhar (sem financeiro nem utilizadores).
		boolean courierOnly = actor != null && actor.hasRole("COURIER")
				&& !actor.hasAnyRole("ADMIN", "MANAGER", "FINANCE", "WAREHOUSE");
		List<SyncChange> page = courierOnly
				? changeRepository.findByServerSequenceGreaterThanAndEntityTypeInOrderByServerSequenceAsc(from,
						COURIER_ENTITY_TYPES, request)
				: changeRepository.findByServerSequenceGreaterThanOrderByServerSequenceAsc(from, request);
		boolean hasMore = page.size() > size;
		List<SyncChange> changes = hasMore ? page.subList(0, size) : page;
		long next = changes.isEmpty() ? from : changes.get(changes.size() - 1).getServerSequence();

		Instant now = Instant.now();
		SyncCursor syncCursor = cursorRepository.findById(deviceId)
				.orElseGet(() -> new SyncCursor(deviceId, actor.id(), from, now));
		syncCursor.pulledTo(next, now);
		cursorRepository.save(syncCursor);

		List<SyncChangeView> views = changes.stream().map(this::toView).toList();
		return new SyncPullResponse(views, Long.toString(next), hasMore, now);
	}

	private SyncEventResultView processOne(String deviceId, SyncEventEnvelope event, AuthenticatedUser actor) {
		if (event == null) {
			return new SyncEventResultView(null, "REJECTED", null, "INVALID_EVENT",
					"O lote contém um evento vazio.", null);
		}
		UUID actorId = eventActorId(event, actor);
		String envelopeDevice = event.deviceId();
		if (StringUtils.hasText(envelopeDevice) && !deviceId.equals(envelopeDevice.trim())) {
			return resultRecorder.recordRejected(deviceId, actorId, event, "DEVICE_MISMATCH",
					"O device_id do evento não corresponde ao cabeçalho X-Device-Id.");
		}
		try {
			return processor.process(deviceId, actor, event);
		}
		catch (ApiException exception) {
			return resultRecorder.recordRejected(deviceId, actorId, event,
					exception.getCode() == null ? "REJECTED" : exception.getCode(), exception.getMessage());
		}
		catch (RuntimeException exception) {
			log.error("Falha ao aplicar evento de sincronização {} ({}) no dispositivo {}",
					event.eventId(), event.eventType(), deviceId, exception);
			return resultRecorder.recordRejected(deviceId, actorId, event, "INTERNAL_ERROR",
					"Não foi possível aplicar o evento no servidor.");
		}
	}

	private UUID eventActorId(SyncEventEnvelope event, AuthenticatedUser actor) {
		if (StringUtils.hasText(event.actorId())) {
			try {
				return UUID.fromString(event.actorId().trim());
			}
			catch (IllegalArgumentException ignored) {
				// O cliente pode enviar um identificador local (ex.: "local")
				// antes de conhecer o utilizador; usa-se o ator autenticado.
			}
		}
		return actor == null ? null : actor.id();
	}

	@SuppressWarnings("unchecked")
	private SyncChangeView toView(SyncChange change) {
		Map<String, Object> data;
		try {
			data = objectMapper.readValue(change.getPayload(), Map.class);
		}
		catch (RuntimeException exception) {
			data = Map.of();
		}
		return new SyncChangeView(change.getServerSequence(), change.getEntityType(), change.getEntityId(),
				change.getOperation(), change.getAggregateVersion(), data, change.getOccurredAt());
	}

	private void touchPush(String deviceId, AuthenticatedUser actor) {
		Instant now = Instant.now();
		SyncCursor cursor = cursorRepository.findById(deviceId)
				.orElseGet(() -> new SyncCursor(deviceId, actor.id(), 0L, now));
		cursor.pushedAt(now);
		cursorRepository.save(cursor);
	}

	private String requireDevice(String headerDeviceId) {
		if (!StringUtils.hasText(headerDeviceId)) {
			throw ApiException.badRequest("DEVICE_REQUIRED", "Indique o dispositivo em X-Device-Id.");
		}
		return headerDeviceId.trim();
	}
}
