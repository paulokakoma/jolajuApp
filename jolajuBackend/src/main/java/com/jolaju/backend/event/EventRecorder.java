package com.jolaju.backend.event;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

import com.jolaju.backend.security.AuthenticatedUser;
import org.springframework.stereotype.Service;
import tools.jackson.databind.ObjectMapper;

@Service
public class EventRecorder {

	private final OperationalEventRepository repository;
	private final ObjectMapper objectMapper;

	public EventRecorder(OperationalEventRepository repository, ObjectMapper objectMapper) {
		this.repository = repository;
		this.objectMapper = objectMapper;
	}

	public OperationalEvent record(String eventType, String aggregateType, UUID aggregateId,
			AuthenticatedUser actor, String deviceId, Map<String, Object> payload) {
		Instant now = Instant.now();
		String actorRole = actor == null ? null : actor.roles().stream().sorted().findFirst().orElse(null);
		UUID actorId = actor == null ? null : actor.id();

		String json;
		try {
			json = objectMapper.writeValueAsString(payload);
		}
		catch (RuntimeException exception) {
			throw new IllegalStateException("Não foi possível serializar o evento " + eventType, exception);
		}

		OperationalEvent event = new OperationalEvent(
				UUID.randomUUID(),
				eventType,
				1,
				aggregateType,
				aggregateId,
				actorId,
				actorRole,
				deviceId,
				null,
				now,
				now,
				null,
				null,
				UUID.randomUUID().toString(),
				json);

		return repository.save(event);
	}

}
