package com.jolaju.backend;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import java.util.concurrent.atomic.AtomicInteger;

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
class FinanceAndDeliveryFlowIntegrationTest {

	private static final AtomicInteger PHONE_SEQUENCE = new AtomicInteger(10_000_000);

	@Autowired
	private MockMvc mockMvc;

	@Autowired
	private ObjectMapper objectMapper;

	@Test
	void deliveryCompletionAndFinanceFlow() throws Exception {
		String token = login();

		String clientId = createClient(token);
		String productId = createProduct(token);
		String orderId = createOrder(token, clientId, productId);

		MvcResult deliveryCreated = mockMvc.perform(post("/api/v1/deliveries")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", "test-device")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of("orderId", orderId))))
				.andExpect(status().isCreated())
				.andExpect(jsonPath("$.code").value(org.hamcrest.Matchers.startsWith("ENT-")))
				.andExpect(jsonPath("$.status").value("PENDENTE"))
				.andExpect(jsonPath("$.items.length()").value(1))
				.andReturn();
		JsonNode delivery = objectMapper.readTree(deliveryCreated.getResponse().getContentAsString());
		String deliveryId = delivery.get("id").asText();
		String deliveryItemId = delivery.get("items").get(0).get("id").asText();

		mockMvc.perform(post("/api/v1/deliveries/{id}/start", deliveryId)
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", "test-device"))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.status").value("EM_ROTA"));

		mockMvc.perform(post("/api/v1/deliveries/{id}/complete", deliveryId)
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", "test-device")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"items", List.of(Map.of("deliveryItemId", deliveryItemId, "quantityDelivered", 2)),
								"paymentAmount", 3000.00,
								"paymentMethod", "DINHEIRO"))))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.status").value("CONCLUIDA"))
				.andExpect(jsonPath("$.items[0].quantityDelivered").value(2));

		mockMvc.perform(get("/api/v1/finance/movements")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.param("deliveryId", deliveryId))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.content.length()").value(1))
				.andExpect(jsonPath("$.content[0].movementType").value("ENTRADA"))
				.andExpect(jsonPath("$.content[0].amount").value(3000.00));

		String outCategoryId = createCategory(token, "Combustível", "SAIDA");

		mockMvc.perform(post("/api/v1/finance/movements")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", "test-device")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"movementType", "ENTRADA",
								"amount", 100.00,
								"categoryId", outCategoryId,
								"description", "Tipo errado",
								"paymentMethod", "DINHEIRO"))))
				.andExpect(status().isBadRequest())
				.andExpect(jsonPath("$.code").value("CATEGORY_TYPE_MISMATCH"));

		mockMvc.perform(get("/api/v1/finance/summary"))
				.andExpect(status().isUnauthorized());

		MvcResult movementCreated = mockMvc.perform(post("/api/v1/finance/movements")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", "test-device")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"movementType", "SAIDA",
								"amount", 500.00,
								"categoryId", outCategoryId,
								"description", "Combustível da carrinha",
								"paymentMethod", "TRANSFERENCIA"))))
				.andExpect(status().isCreated())
				.andExpect(jsonPath("$.movementType").value("SAIDA"))
				.andReturn();
		String movementId = objectMapper.readTree(movementCreated.getResponse().getContentAsString())
				.get("id").asText();

		mockMvc.perform(get("/api/v1/finance/summary")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.totalIn").value(3000.00))
				.andExpect(jsonPath("$.totalOut").value(500.00))
				.andExpect(jsonPath("$.balance").value(2500.00));

		mockMvc.perform(post("/api/v1/finance/movements/{id}/reverse", movementId)
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", "test-device")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of("reason", "Registo duplicado"))))
				.andExpect(status().isCreated())
				.andExpect(jsonPath("$.movementType").value("ENTRADA"))
				.andExpect(jsonPath("$.reversedMovementId").value(movementId));

		String payableId = createPayable(token, outCategoryId);

		MvcResult occurrences = mockMvc.perform(get("/api/v1/finance/payables/{id}/occurrences", payableId)
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.length()").value(org.hamcrest.Matchers.greaterThan(0)))
				.andReturn();
		JsonNode firstOccurrence = objectMapper.readTree(occurrences.getResponse().getContentAsString()).get(0);
		String occurrenceId = firstOccurrence.get("id").asText();

		mockMvc.perform(post("/api/v1/finance/payable-occurrences/{id}/pay", occurrenceId)
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", "test-device")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"amount", 250000.00,
								"paymentMethod", "TRANSFERENCIA",
								"reference", "TRF-001"))))
				.andExpect(status().isCreated())
				.andExpect(jsonPath("$.occurrence.status").value("PAGA"))
				.andExpect(jsonPath("$.movement.movementType").value("SAIDA"))
				.andExpect(jsonPath("$.movement.payableOccurrenceId").value(occurrenceId));

		mockMvc.perform(patch("/api/v1/finance/payables/{id}", payableId)
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", "test-device")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"name", "Renda do armazém (atualizada)",
								"payee", "Senhorio",
								"categoryId", outCategoryId,
								"payableType", "FIXA",
								"estimatedAmount", 260000.00,
								"fixedAmount", 260000.00,
								"dueDay", 5,
								"recurrence", "MENSAL",
								"startDate", LocalDate.now(ZoneOffset.UTC).toString()))))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.payable.estimatedAmount").value(260000.00));

		mockMvc.perform(post("/api/v1/finance/payables/{id}/cancel", payableId)
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of("reason", "Contrato terminado"))))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.active").value(false));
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
		String phone = "9" + PHONE_SEQUENCE.incrementAndGet();
		MvcResult result = mockMvc.perform(post("/api/v1/clients")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", "test-device")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"name", "Cliente Financeiro",
								"phone", phone,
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
								"name", "Garrafão 20L",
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
										"quantity", 2,
										"unitPrice", 1500.00))))))
				.andExpect(status().isCreated())
				.andExpect(jsonPath("$.totalAmount").value(3000.00))
				.andReturn();
		return objectMapper.readTree(result.getResponse().getContentAsString()).get("id").asText();
	}

	private String createCategory(String token, String name, String type) throws Exception {
		MvcResult result = mockMvc.perform(post("/api/v1/finance/categories")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"name", name,
								"type", type))))
				.andExpect(status().isCreated())
				.andReturn();
		return objectMapper.readTree(result.getResponse().getContentAsString()).get("id").asText();
	}

	private String createPayable(String token, String categoryId) throws Exception {
		MvcResult result = mockMvc.perform(post("/api/v1/finance/payables")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
						.header("X-Device-Id", "test-device")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"name", "Renda do armazém",
								"payee", "Senhorio",
								"categoryId", categoryId,
								"payableType", "FIXA",
								"estimatedAmount", 250000.00,
								"fixedAmount", 250000.00,
								"dueDay", 5,
								"alertDaysBefore", 2,
								"recurrence", "MENSAL",
								"startDate", LocalDate.now(ZoneOffset.UTC).withDayOfMonth(1).toString()))))
				.andExpect(status().isCreated())
				.andExpect(jsonPath("$.occurrences.length()").value(org.hamcrest.Matchers.greaterThan(0)))
				.andReturn();
		return objectMapper.readTree(result.getResponse().getContentAsString())
				.get("payable").get("id").asText();
	}
}
