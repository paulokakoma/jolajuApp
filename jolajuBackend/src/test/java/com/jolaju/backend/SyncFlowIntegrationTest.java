package com.jolaju.backend;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class SyncFlowIntegrationTest {

	private static final String DEVICE = "sync-test-device";

	@Autowired
	private MockMvc mockMvc;

	@Autowired
	private ObjectMapper objectMapper;

	@Test
	void pushIsIdempotentAndPullFollowsCursor() throws Exception {
		String token = login();
		UUID clientId = UUID.randomUUID();
		UUID orderId = UUID.randomUUID();
		UUID deliveryId = UUID.randomUUID();

		Map<String, Object> clientPayload = new LinkedHashMap<>();
		clientPayload.put("client_id", clientId.toString());
		clientPayload.put("name", "Cliente Offline");
		clientPayload.put("phone", "923000001");
		clientPayload.put("phone_raw", "923 000 001");
		clientPayload.put("block", "Bloco S");
		clientPayload.put("residence_type", "CASA");
		clientPayload.put("location_reference", "Rua do Sync, casa 7");
		clientPayload.put("status", "PROSPECTO");
		clientPayload.put("source", "WINDOWS");
		clientPayload.put("consent_operational", true);
		clientPayload.put("consent_marketing", false);
		clientPayload.put("consent_version", "v1");

		UUID clientEventId = UUID.randomUUID();
		Map<String, Object> clientEvent = event(clientEventId, "CLIENT_CREATED", clientId, clientPayload);

		push(token, List.of(clientEvent))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.results.length()").value(1))
				.andExpect(jsonPath("$.results[0].event_id").value(clientEventId.toString()))
				.andExpect(jsonPath("$.results[0].status").value("ACCEPTED"))
				.andExpect(jsonPath("$.results[0].server_sequence").isNumber());

		push(token, List.of(clientEvent))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.results[0].status").value("DUPLICATE"));

		Map<String, Object> tampered = new LinkedHashMap<>(clientPayload);
		tampered.put("name", "Cliente Alterado");
		push(token, List.of(event(clientEventId, "CLIENT_CREATED", clientId, tampered)))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.results[0].status").value("CONFLICT"))
				.andExpect(jsonPath("$.results[0].code").value("IDEMPOTENCY_PAYLOAD_MISMATCH"));

		push(token, List.of(event(UUID.randomUUID(), "DESCONHECIDO", UUID.randomUUID(), Map.of())))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.results[0].status").value("REJECTED"))
				.andExpect(jsonPath("$.results[0].code").value("UNKNOWN_EVENT_TYPE"));

		Map<String, Object> mismatched = event(UUID.randomUUID(), "CLIENT_CREATED", UUID.randomUUID(),
				Map.of("name", "Outro", "phone", "923000009"));
		mismatched.put("device_id", "outro-dispositivo");
		push(token, List.of(mismatched))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.results[0].status").value("REJECTED"))
				.andExpect(jsonPath("$.results[0].code").value("DEVICE_MISMATCH"));

		Map<String, Object> orderPayload = new LinkedHashMap<>();
		orderPayload.put("order_id", orderId.toString());
		orderPayload.put("code", "ENC-OFF-1");
		orderPayload.put("client_id", clientId.toString());
		orderPayload.put("status", "NOVA");
		orderPayload.put("description", "Garrafão 20L");
		orderPayload.put("bottles_full", 2);
		orderPayload.put("bottles_empty", 0);
		orderPayload.put("total_amount", 3000.00);
		orderPayload.put("delivery", Map.of(
				"delivery_id", deliveryId.toString(),
				"code", "ENT-OFF-1",
				"scheduled_at", "2026-12-09T09:00:00Z"));

		push(token, List.of(event(UUID.randomUUID(), "ORDER_CREATED", orderId, orderPayload)))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.results[0].status").value("ACCEPTED"));

		MvcResult firstPull = mockMvc.perform(get("/api/v1/sync/pull")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", DEVICE)
						.param("limit", "1000"))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.changes").isArray())
				.andReturn();
		JsonNode changes = objectMapper.readTree(firstPull.getResponse().getContentAsString()).get("changes");
		List<Long> sequences = new ArrayList<>();
		boolean foundClient = false;
		boolean foundOrder = false;
		for (JsonNode change : changes) {
			sequences.add(change.get("server_sequence").asLong());
			if ("CLIENT".equals(change.get("entity_type").asText())
					&& clientId.toString().equals(change.get("entity_id").asText())) {
				foundClient = true;
			}
			if ("ORDER".equals(change.get("entity_type").asText())
					&& orderId.toString().equals(change.get("entity_id").asText())) {
				foundOrder = true;
			}
		}
		org.junit.jupiter.api.Assertions.assertTrue(foundClient, "change feed deve conter o cliente");
		org.junit.jupiter.api.Assertions.assertTrue(foundOrder, "change feed deve conter a encomenda");
		for (int index = 1; index < sequences.size(); index++) {
			org.junit.jupiter.api.Assertions.assertTrue(sequences.get(index - 1) < sequences.get(index),
					"server_sequence deve ser monotónico");
		}

		MvcResult page = mockMvc.perform(get("/api/v1/sync/pull")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", DEVICE)
						.param("cursor", "0")
						.param("limit", "1"))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.changes.length()").value(1))
				.andExpect(jsonPath("$.has_more").value(true))
				.andReturn();
		JsonNode pageBody = objectMapper.readTree(page.getResponse().getContentAsString());
		long cursor = Long.parseLong(pageBody.get("cursor").asText());
		long firstSequence = pageBody.get("changes").get(0).get("server_sequence").asLong();
		org.junit.jupiter.api.Assertions.assertEquals(firstSequence, cursor);

		MvcResult secondPage = mockMvc.perform(get("/api/v1/sync/pull")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", DEVICE)
						.param("cursor", Long.toString(cursor))
						.param("limit", "1"))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.changes.length()").value(1))
				.andReturn();
		long secondSequence = objectMapper.readTree(secondPage.getResponse().getContentAsString())
				.get("changes").get(0).get("server_sequence").asLong();
		org.junit.jupiter.api.Assertions.assertTrue(secondSequence > cursor,
				"o cursor deve devolver apenas alterações posteriores");

		mockMvc.perform(get("/api/v1/sync/pull")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token))
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.code").value("DEVICE_REQUIRED"));

		mockMvc.perform(get("/api/v1/sync/pull").header("X-Device-Id", DEVICE))
				.andExpect(status().isUnauthorized());
	}

	private org.springframework.test.web.servlet.ResultActions push(String token, List<Map<String, Object>> events)
			throws Exception {
		return mockMvc.perform(post("/api/v1/sync/push")
				.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
				.header("X-Device-Id", DEVICE)
				.contentType(MediaType.APPLICATION_JSON)
				.content(objectMapper.writeValueAsString(Map.of("device_id", DEVICE, "events", events))));
	}

	private Map<String, Object> event(UUID eventId, String type, UUID aggregateId,
			Map<String, Object> payload) {
		Map<String, Object> event = new LinkedHashMap<>();
		event.put("event_id", eventId.toString());
		event.put("event_type", type);
		event.put("schema_version", 1);
		event.put("occurred_at", "2026-12-08T10:00:00Z");
		event.put("device_id", DEVICE);
		event.put("actor_id", "local");
		event.put("aggregate_type", type.startsWith("CLIENT") ? "CLIENT" : "ORDER");
		event.put("aggregate_id", aggregateId.toString());
		event.put("payload", payload);
		return event;
	}

	private String login() throws Exception {
		MvcResult result = mockMvc.perform(post("/api/v1/auth/login")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"username", "admin",
								"password", "admin123"))))
				.andExpect(status().isOk())
				.andReturn();
		return objectMapper.readTree(result.getResponse().getContentAsString()).get("accessToken").asText();
	}
}
