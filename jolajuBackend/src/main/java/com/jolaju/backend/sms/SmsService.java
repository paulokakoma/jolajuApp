package com.jolaju.backend.sms;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.sync.SyncChangeRecorder;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

/**
 * SMS aos clientes: as apps põem na fila (também offline, via
 * sincronização); o servidor envia pela MIMO em segundo plano.
 */
@Service
public class SmsService {

	private static final Logger log = LoggerFactory.getLogger(SmsService.class);
	private static final int MAX_ATTEMPTS = 3;
	private static final int MAX_LENGTH = 640;

	private final SmsMessageRepository repository;
	private final MimoClient mimo;
	private final SyncChangeRecorder changes;

	public SmsService(SmsMessageRepository repository, MimoClient mimo, SyncChangeRecorder changes) {
		this.repository = repository;
		this.mimo = mimo;
		this.changes = changes;
	}

	/** Põe um SMS na fila (idempotente pelo id gerado na app). */
	@Transactional
	public SmsMessage queue(UUID id, UUID clientId, String phone, String text, UUID actorId, String deviceId) {
		SmsMessage existing = repository.findById(id).orElse(null);
		if (existing != null) {
			return existing;
		}
		String number = MimoClient.localNumber(phone);
		if (!number.matches("9\\d{8}")) {
			throw ApiException.badRequest("INVALID_PHONE", "Telefone inválido para SMS: " + phone);
		}
		if (!StringUtils.hasText(text)) {
			throw ApiException.badRequest("INVALID_TEXT", "A mensagem está vazia.");
		}
		String body = text.trim();
		if (body.length() > MAX_LENGTH) {
			body = body.substring(0, MAX_LENGTH);
		}
		SmsMessage sms = repository.save(new SmsMessage(id, clientId, number, body, actorId, Instant.now()));
		record(sms, "CREATED", actorId, deviceId);
		return sms;
	}

	/** Desligado com JOLAJU_SMS_ENABLED=false: os SMS ficam pendentes, sem contactar a MIMO. */
	@org.springframework.beans.factory.annotation.Value("${jolaju.sms.enabled:true}")
	private boolean enabled = true;

	/** Envia os SMS pendentes (a cada 30 s). Sem token configurado, não faz nada. */
	@Scheduled(fixedDelayString = "${jolaju.sms.send-interval-ms:30000}", initialDelay = 20000)
	@Transactional
	public void sendPending() {
		if (!enabled || !mimo.configured()) {
			return;
		}
		for (SmsMessage sms : repository.findTop50ByStatusOrderByCreatedAtAsc(SmsMessage.PENDENTE)) {
			MimoClient.Result result = mimo.send(sms.getPhone(), sms.getText());
			Instant now = Instant.now();
			if (result.offline()) {
				// MIMO em baixo: guarda o motivo e tenta tudo no próximo ciclo.
				sms.waiting(result.error(), now);
				repository.save(sms);
				log.warn("MIMO sem resposta; SMS ficam pendentes: {}", result.error());
				return;
			}
			if (result.ok()) {
				sms.sent(result.providerId(), now);
			}
			else {
				sms.failed(result.error(), sms.getAttempts() + 1 >= MAX_ATTEMPTS, now);
				log.warn("SMS {} não enviado: {}", sms.getId(), result.error());
			}
			repository.save(sms);
			record(sms, "UPDATED", null, "sistema");
		}
	}

	@Transactional(readOnly = true)
	public List<SmsMessage> list(UUID clientId) {
		return clientId == null ? repository.findTop200ByOrderByCreatedAtDesc()
				: repository.findTop100ByClientIdOrderByCreatedAtDesc(clientId);
	}

	public static Map<String, Object> view(SmsMessage s) {
		Map<String, Object> m = new java.util.LinkedHashMap<>();
		m.put("id", s.getId());
		m.put("clientId", s.getClientId());
		m.put("phone", s.getPhone());
		m.put("text", s.getText());
		m.put("status", s.getStatus());
		m.put("error", s.getError());
		m.put("createdAt", s.getCreatedAt());
		m.put("sentAt", s.getSentAt());
		return m;
	}

	private void record(SmsMessage sms, String operation, UUID actorId, String deviceId) {
		changes.record("SMS", sms.getId(), operation, view(sms), actorId, deviceId);
	}
}
