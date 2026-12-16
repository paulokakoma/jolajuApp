package com.jolaju.backend.sms;

import java.net.http.HttpClient;
import java.time.Duration;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.util.StringUtils;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientResponseException;

/**
 * Envio de SMS pela MIMO (Angola). Token e endereço vêm de segredos
 * ({@code JOLAJU_MIMO_TOKEN}, {@code JOLAJU_MIMO_BASE_URL}); o token segue
 * como {@code ?token=} em cada pedido.
 */
@Component
public class MimoClient {

	private final RestClient http;
	private final String token;
	private final String sender;

	public MimoClient(@Value("${jolaju.sms.mimo.base-url:https://api.mimo.it.ao/mimosms/v1}") String baseUrl,
			@Value("${jolaju.sms.mimo.token:}") String token,
			@Value("${jolaju.sms.mimo.sender:}") String sender) {
		// Com prazos: se a MIMO não responder, o envio falha e tenta-se mais
		// tarde, em vez de prender a tarefa de envio para sempre.
		JdkClientHttpRequestFactory factory = new JdkClientHttpRequestFactory(HttpClient.newBuilder()
				.connectTimeout(Duration.ofSeconds(10)).version(HttpClient.Version.HTTP_1_1).build());
		factory.setReadTimeout(Duration.ofSeconds(30));
		this.http = RestClient.builder().baseUrl(baseUrl).requestFactory(factory).build();
		this.token = token;
		this.sender = sender;
	}

	public boolean configured() {
		return StringUtils.hasText(token);
	}

	/**
	 * Resultado de um envio: id da MIMO, ou o erro. {@code offline}: a MIMO
	 * não respondeu (não conta como tentativa; volta a tentar-se depois).
	 */
	public record Result(boolean ok, String providerId, String error, boolean offline) {
	}

	/**
	 * Envia [text] para um número angolano (9 dígitos, sem +244). Sem
	 * remetente configurado, a MIMO usa o remetente por omissão da conta.
	 */
	@SuppressWarnings("unchecked")
	public Result send(String phone, String text) {
		Map<String, Object> body = new LinkedHashMap<>();
		if (StringUtils.hasText(sender)) {
			body.put("sender", sender);
		}
		body.put("recipients", localNumber(phone));
		body.put("text", text);
		try {
			Map<String, Object> response = http.post()
					.uri(uri -> uri.path("/message/send").queryParam("token", token).build())
					.contentType(MediaType.APPLICATION_JSON)
					.body(body)
					.retrieve()
					.body(Map.class);
			if (response == null) {
				return new Result(false, null, "Resposta vazia da MIMO.", false);
			}
			if ("ERROR".equals(String.valueOf(response.get("status")))) {
				return new Result(false, null, String.valueOf(response.get("details")), false);
			}
			Object id = response.get("id");
			Object recipients = response.get("recipients");
			if (recipients instanceof List<?> list && !list.isEmpty() && list.get(0) instanceof Map<?, ?> first
					&& first.get("messageId") != null) {
				id = first.get("messageId");
			}
			return new Result(true, id == null ? null : String.valueOf(id).trim(), null, false);
		}
		catch (RestClientResponseException exception) {
			return new Result(false, null, "MIMO " + exception.getStatusCode().value() + ": "
					+ exception.getResponseBodyAsString(), false);
		}
		catch (RuntimeException exception) {
			return new Result(false, null, "Sem ligação à MIMO: " + exception.getMessage(), true);
		}
	}

	/** "+244923456789" / "244923456789" / "923456789" → "923456789". */
	static String localNumber(String phone) {
		String digits = phone == null ? "" : phone.replaceAll("\\D", "");
		if (digits.startsWith("244") && digits.length() == 12) {
			return digits.substring(3);
		}
		return digits;
	}
}
