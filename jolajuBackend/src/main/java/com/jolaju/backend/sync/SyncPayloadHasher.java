package com.jolaju.backend.sync;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import java.util.Map;

import tools.jackson.databind.ObjectMapper;

/**
 * Hash determinístico do payload de um evento, usado na deteção de reenvios
 * com o mesmo event_id mas conteúdo diferente.
 */
public final class SyncPayloadHasher {

	private static final ObjectMapper MAPPER = new ObjectMapper();

	private SyncPayloadHasher() {
	}

	public static String hash(Map<String, Object> payload) {
		try {
			String json = MAPPER.writeValueAsString(payload == null ? Map.of() : payload);
			MessageDigest digest = MessageDigest.getInstance("SHA-256");
			return HexFormat.of().formatHex(digest.digest(json.getBytes(StandardCharsets.UTF_8)));
		}
		catch (NoSuchAlgorithmException | RuntimeException exception) {
			throw new IllegalStateException("Não foi possível calcular o hash do evento.", exception);
		}
	}
}
