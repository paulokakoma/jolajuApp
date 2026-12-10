package com.jolaju.backend.sync;

import java.time.Instant;
import java.util.UUID;

import org.springframework.stereotype.Service;

import tools.jackson.databind.ObjectMapper;

/**
 * Alimenta o change feed usado pelo pull incremental. Deve ser chamado dentro
 * da mesma transação da alteração de domínio.
 */
@Service
public class SyncChangeRecorder {

	private final SyncChangeRepository repository;
	private final ObjectMapper objectMapper;

	public SyncChangeRecorder(SyncChangeRepository repository, ObjectMapper objectMapper) {
		this.repository = repository;
		this.objectMapper = objectMapper;
	}

	public SyncChange record(String entityType, UUID entityId, String operation, Object data) {
		return record(entityType, entityId, operation, null, data, null, null);
	}

	public SyncChange record(String entityType, UUID entityId, String operation, Object data, UUID actorId,
			String deviceId) {
		return record(entityType, entityId, operation, null, data, actorId, deviceId);
	}

	public SyncChange record(String entityType, UUID entityId, String operation, Long aggregateVersion,
			Object data, UUID actorId, String deviceId) {
		String json;
		try {
			json = objectMapper.writeValueAsString(data);
		}
		catch (RuntimeException exception) {
			throw new IllegalStateException(
					"Não foi possível serializar a alteração de sincronização " + entityType + "/" + entityId,
					exception);
		}
		return repository.save(new SyncChange(entityType, entityId, operation, aggregateVersion, json,
				Instant.now(), actorId, deviceId));
	}
}
