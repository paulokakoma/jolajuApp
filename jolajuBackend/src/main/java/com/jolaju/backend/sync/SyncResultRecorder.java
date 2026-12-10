package com.jolaju.backend.sync;

import java.time.Instant;
import java.util.UUID;

import com.jolaju.backend.sync.dto.SyncEventEnvelope;
import com.jolaju.backend.sync.dto.SyncEventResultView;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Grava resultados de eventos rejeitados fora da transação do processador.
 *
 * A transação do processador é revertida quando o evento falha; este serviço
 * corre numa transação própria para que o cliente receba sempre um resultado
 * determinístico (e para que reenvios não repitam efeitos).
 */
@Service
public class SyncResultRecorder {

	private final SyncEventResultRepository resultRepository;

	public SyncResultRecorder(SyncEventResultRepository resultRepository) {
		this.resultRepository = resultRepository;
	}

	@Transactional
	public SyncEventResultView recordRejected(String deviceId, UUID actorId, SyncEventEnvelope event,
			String code, String message) {
		if (event.eventId() == null) {
			return new SyncEventResultView(null, "REJECTED", null, code, message, null);
		}
		if (resultRepository.existsById(event.eventId())) {
			SyncEventResult existing = resultRepository.findById(event.eventId()).orElseThrow();
			return new SyncEventResultView(event.eventId(), existing.getStatus(), existing.getServerSequence(),
					existing.getCode(), existing.getMessage(), existing.getAggregateVersion());
		}
		SyncEventResult result = new SyncEventResult(event.eventId(), deviceId, actorId,
				event.eventType() == null ? "UNKNOWN" : event.eventType(), 
				event.schemaVersion() == null ? 1 : event.schemaVersion(), "REJECTED", null, code,
				message, null, SyncPayloadHasher.hash(event.payload()), Instant.now());
		resultRepository.save(result);
		return new SyncEventResultView(event.eventId(), "REJECTED", null, code, message, null);
	}
}
