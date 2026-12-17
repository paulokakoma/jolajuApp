package com.jolaju.backend;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.Map;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import tools.jackson.databind.ObjectMapper;

@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
class AuthFlowIntegrationTest {

	@Autowired
	private MockMvc mockMvc;

	@Autowired
	private ObjectMapper objectMapper;

	@Test
	void loginAndCreateClientFlow() throws Exception {
		String accessToken = login();

		String createBody = objectMapper.writeValueAsString(Map.of(
				"name", "Maria Domingos",
				"phone", "923456789",
				"block", "Bloco C",
				"residenceType", "CASA",
				"locationReference", "Rua das Acácias, casa 12",
				"consentOperational", true));

		MvcResult created = mockMvc.perform(post("/api/v1/clients")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)
						.header("X-Device-Id", "windows-test")
						.contentType(MediaType.APPLICATION_JSON)
						.content(createBody))
				.andExpect(status().isCreated())
				.andExpect(jsonPath("$.code").value(org.hamcrest.Matchers.startsWith("CLI-")))
				.andExpect(jsonPath("$.phone").value("+244923456789"))
				.andExpect(jsonPath("$.status").value("PROSPECTO"))
				.andReturn();

		String clientId = objectMapper.readTree(created.getResponse().getContentAsString()).get("id").asText();

		mockMvc.perform(get("/api/v1/clients/check-phone")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)
						.param("phone", "0923 456 789"))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.exists").value(true))
				.andExpect(jsonPath("$.clientCode").value(org.hamcrest.Matchers.startsWith("CLI-")));

		mockMvc.perform(post("/api/v1/clients")
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)
						.contentType(MediaType.APPLICATION_JSON)
						.content(createBody))
				.andExpect(status().isConflict())
				.andExpect(jsonPath("$.code").value("DUPLICATE_PHONE"));

		mockMvc.perform(patch("/api/v1/clients/{id}/status", clientId)
						.header(HttpHeaders.AUTHORIZATION, "Bearer " + accessToken)
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of("status", "INTERESSADO"))))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.status").value("INTERESSADO"));
	}

	@Test
	void defaultOperatorCanLoginForDoorToDoorRegistration() throws Exception {
		mockMvc.perform(post("/api/v1/auth/login")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"username", "lando",
								"password", "lando123"))))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.user.roles", org.hamcrest.Matchers.hasItem("OPERATOR")));
	}

	@Test
	void rejectsUnauthenticatedRequests() throws Exception {
		mockMvc.perform(get("/api/v1/clients"))
				.andExpect(status().isUnauthorized());
	}

	@Test
	void rejectsInvalidCredentials() throws Exception {
		mockMvc.perform(post("/api/v1/auth/login")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"username", "admin",
								"password", "errada"))))
				.andExpect(status().isUnauthorized())
				.andExpect(jsonPath("$.code").value("INVALID_CREDENTIALS"));
	}

	@Test
	void refreshRotatesTokenAndLogoutRevokesIt() throws Exception {
		var tokens = loginTokens();

		MvcResult refreshed = mockMvc.perform(post("/api/v1/auth/refresh")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"refreshToken", tokens.get("refreshToken").asText()))))
				.andExpect(status().isOk())
				.andReturn();

		var rotated = objectMapper.readTree(refreshed.getResponse().getContentAsString());
		String rotatedRefresh = rotated.get("refreshToken").asText();

		mockMvc.perform(post("/api/v1/auth/logout")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"refreshToken", rotatedRefresh))))
				.andExpect(status().isNoContent());

		mockMvc.perform(post("/api/v1/auth/refresh")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"refreshToken", rotatedRefresh))))
				.andExpect(status().isUnauthorized())
				.andExpect(jsonPath("$.code").value("INVALID_REFRESH_TOKEN"));
	}

	private String login() throws Exception {
		return loginTokens().get("accessToken").asText();
	}

	private tools.jackson.databind.JsonNode loginTokens() throws Exception {
		MvcResult result = mockMvc.perform(post("/api/v1/auth/login")
						.contentType(MediaType.APPLICATION_JSON)
						.content(objectMapper.writeValueAsString(Map.of(
								"username", "admin",
								"password", "admin123"))))
				.andExpect(status().isOk())
				.andExpect(jsonPath("$.accessToken").isNotEmpty())
				.andExpect(jsonPath("$.refreshToken").isNotEmpty())
				.andReturn();

		return objectMapper.readTree(result.getResponse().getContentAsString());
	}

}
