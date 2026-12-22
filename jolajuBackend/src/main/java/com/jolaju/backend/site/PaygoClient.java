package com.jolaju.backend.site;

import java.math.BigDecimal;
import java.net.http.HttpClient;
import java.time.Duration;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.LinkedHashMap;
import java.util.Map;

import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.util.StringUtils;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientResponseException;

import com.jolaju.backend.common.api.ApiException;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/** API da PayGo: cria pagamentos por referência e consulta o seu estado. */
@Component
public class PaygoClient {

	private final RestClient http;
	private final PaygoProperties properties;
	private final ObjectMapper mapper;

	public PaygoClient(PaygoProperties properties, ObjectMapper mapper) {
		JdkClientHttpRequestFactory factory = new JdkClientHttpRequestFactory(HttpClient.newBuilder()
				.connectTimeout(Duration.ofSeconds(10)).version(HttpClient.Version.HTTP_1_1).build());
		factory.setReadTimeout(Duration.ofSeconds(30));
		this.http = RestClient.builder().baseUrl(properties.getBaseUrl()).requestFactory(factory).build();
		this.properties = properties;
		this.mapper = mapper;
	}

	public boolean configured() {
		return StringUtils.hasText(properties.getApiKey());
	}

	/** Referência Multicaixa emitida pela PayGo. */
	public record Reference(String paymentId, BigDecimal amount, String entity, String referenceNumber,
			Instant expiresAt) {
	}

	/** Estado de um pagamento na PayGo (pending, completed, failed, cancelled) e o montante. */
	public record Status(String status, BigDecimal amount) {
	}

	public Reference createReference(String productId, String name, String email, String phone) {
		Map<String, Object> body = new LinkedHashMap<>();
		body.put("product_id", productId);
		body.put("payment_method", "reference");
		body.put("customer_name", name);
		body.put("customer_email", email);
		body.put("customer_phone", phone);
		JsonNode response = call(() -> http.post().uri("/payments")
				.header("x-api-key", properties.getApiKey())
				.contentType(MediaType.APPLICATION_JSON)
				.body(body)
				.retrieve()
				.body(String.class));
		JsonNode reference = response.path("reference");
		String paymentId = text(response, "payment_id");
		String entity = text(reference, "entity");
		String number = text(reference, "reference_number");
		if (paymentId == null || entity == null || number == null) {
			throw unavailable("A PayGo não devolveu a referência.");
		}
		String expires = text(reference, "expiration_date");
		return new Reference(paymentId, decimal(response, "total_amount"), entity, number,
				expires == null ? null : OffsetDateTime.parse(expires).toInstant());
	}

	public Status status(String paymentId) {
		JsonNode response = call(() -> http.get().uri("/payment-status/{id}", paymentId)
				.header("x-api-key", properties.getApiKey())
				.retrieve()
				.body(String.class));
		JsonNode payment = response.path("payment");
		return new Status(text(payment, "status"), decimal(payment, "amount"));
	}

	private JsonNode call(java.util.function.Supplier<String> request) {
		if (!configured()) {
			throw unavailable("Pagamentos indisponíveis de momento.");
		}
		try {
			String raw = request.get();
			return mapper.readTree(raw == null ? "{}" : raw);
		}
		catch (RestClientResponseException exception) {
			throw unavailable("A PayGo recusou o pedido (" + exception.getStatusCode().value() + ").");
		}
		catch (ApiException exception) {
			throw exception;
		}
		catch (RuntimeException exception) {
			throw unavailable("Sem ligação à PayGo. Tente de novo dentro de momentos.");
		}
	}

	private static ApiException unavailable(String message) {
		return new ApiException(HttpStatus.BAD_GATEWAY, "PAYGO_UNAVAILABLE", message);
	}

	private static String text(JsonNode node, String field) {
		JsonNode value = node.path(field);
		return value.isMissingNode() || value.isNull() ? null : value.asString();
	}

	private static BigDecimal decimal(JsonNode node, String field) {
		JsonNode value = node.path(field);
		return value.isNumber() ? value.decimalValue() : null;
	}
}
