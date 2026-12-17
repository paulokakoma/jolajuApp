package com.jolaju.backend;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicInteger;

import com.jolaju.backend.delivery.DeliveryAssignmentService;
import com.jolaju.backend.delivery.DeliveryRepository;
import com.jolaju.backend.sync.SyncChange;
import com.jolaju.backend.sync.SyncChangeRepository;
import com.jolaju.backend.user.RoleCode;
import com.jolaju.backend.user.User;
import com.jolaju.backend.user.UserRepository;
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
class DeliveryAssignmentIntegrationTest {

	private static final AtomicInteger PHONE_SEQUENCE = new AtomicInteger(20_000_000);

	@Autowired
	private MockMvc mockMvc;

	@Autowired
	private ObjectMapper objectMapper;

	@Autowired
	private DeliveryAssignmentService assignmentService;

	@Autowired
	private DeliveryRepository deliveryRepository;

	@Autowired
	private UserRepository userRepository;

	@Autowired
	private SyncChangeRepository syncChangeRepository;

	@Test
	void defaultCourierIsReadyAtStartup() {
		User courier = userRepository.findByUsernameIgnoreCase("entregador").orElseThrow();
		assertTrue(courier.isActive());
		assertTrue(courier.roleCodes().contains(RoleCode.COURIER.name()));
	}

	@Test
	void assignsDuePendingDeliveryToDefaultCourierAndPublishesChange() throws Exception {
		String token = login();
		String clientId = createClient(token);
		String productId = createProduct(token);
		String orderId = createOrder(token, clientId, productId);
		String deliveryId = createDelivery(token, orderId);
		UUID defaultCourierId = userRepository.findByUsernameIgnoreCase("entregador").orElseThrow().getId();

		mockMvc.perform(get("/api/v1/deliveries/{id}", deliveryId)
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.courierId").doesNotExist());

		long cursor = syncChangeRepository.count();
		assignmentService.assignPending();

		mockMvc.perform(get("/api/v1/deliveries/{id}", deliveryId)
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.courierId").value(defaultCourierId.toString()));

		// A atribuição é publicada no change feed: é assim que as apps de gestão
		// e do entregador a recebem na sincronização seguinte.
		List<SyncChange> changes = syncChangeRepository.findAll().stream()
				.filter(c -> c.getServerSequence() > cursor)
				.filter(c -> "DELIVERY".equals(c.getEntityType()))
				.filter(c -> deliveryId.equals(c.getEntityId().toString()))
				.filter(c -> "UPDATED".equals(c.getOperation()))
				.toList();
		assertEquals(1, changes.size());
		JsonNode payload = objectMapper.readTree(changes.get(0).getPayload());
		assertEquals(defaultCourierId.toString(), payload.get("courierId").asText());
		assertNotNull(payload.get("status"));

		// O trabalho diário é idempotente: não sobrescreve atribuição existente.
		assignmentService.assignPending();
		assertEquals(defaultCourierId,
				deliveryRepository.findById(UUID.fromString(deliveryId)).orElseThrow().getCourierId());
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

	private String createClient(String token) throws Exception {
		MvcResult result = mockMvc.perform(post("/api/v1/clients")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", "test-device")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"name", "Cliente Atribuição",
								"phone", "9" + PHONE_SEQUENCE.incrementAndGet(),
								"block", "Bloco A",
								"residenceType", "CASA",
								"locationReference", "Rua do Teste, casa 1",
								"consentOperational", true))))
				.andExpect(status().isCreated())
				.andReturn();
		return objectMapper.readTree(result.getResponse().getContentAsString()).get("id").asText();
	}

	private String createProduct(String token) throws Exception {
		MvcResult result = mockMvc.perform(post("/api/v1/products")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"name", "Garrafão 20L (atribuição)",
								"sizeLabel", "20L",
								"unitPrice", 1500.00))))
				.andExpect(status().isCreated())
				.andReturn();
		return objectMapper.readTree(result.getResponse().getContentAsString()).get("id").asText();
	}

	private String createOrder(String token, String clientId, String productId) throws Exception {
		MvcResult result = mockMvc.perform(post("/api/v1/orders")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", "test-device")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"clientId", clientId,
								"addressSnapshot", "Rua do Teste, casa 1",
								"items", List.of(Map.of(
										"productId", productId,
										"description", "Garrafão 20L",
										"quantity", 1,
										"unitPrice", 1500.00))))))
				.andExpect(status().isCreated())
				.andReturn();
		return objectMapper.readTree(result.getResponse().getContentAsString()).get("id").asText();
	}

	private String createDelivery(String token, String orderId) throws Exception {
		MvcResult result = mockMvc.perform(post("/api/v1/deliveries")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", "test-device")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"orderId", orderId,
								"scheduledFor", Instant.now().toString()))))
				.andExpect(status().isCreated())
				.andReturn();
		return objectMapper.readTree(result.getResponse().getContentAsString()).get("id").asText();
	}
}
