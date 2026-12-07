package com.jolaju.backend.client;

import java.net.URI;
import java.util.UUID;

import com.jolaju.backend.client.dto.ClientResponse;
import com.jolaju.backend.client.dto.CreateClientRequest;
import com.jolaju.backend.client.dto.PhoneCheckResponse;
import com.jolaju.backend.client.dto.UpdateClientStatusRequest;
import com.jolaju.backend.common.api.PageResponse;
import com.jolaju.backend.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.data.web.PageableDefault;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/clients")
@Tag(name = "Clientes", description = "Cadastro, consulta e estados dos clientes")
@SecurityRequirement(name = "bearerAuth")
public class ClientController {

	private final ClientService service;

	public ClientController(ClientService service) {
		this.service = service;
	}

	@PostMapping
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','COURIER')")
	@Operation(summary = "Criar cliente", description = "Cria um cliente ou prospecto. Não cria encomenda.")
	public ResponseEntity<ClientResponse> create(@Valid @RequestBody CreateClientRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		ClientResponse created = service.create(request, actor, normalizeDeviceId(deviceId));
		return ResponseEntity.created(URI.create("/api/v1/clients/" + created.id())).body(created);
	}

	@GetMapping
	@Operation(summary = "Listar clientes")
	public PageResponse<ClientResponse> list(
			@RequestParam(required = false) String q,
			@RequestParam(required = false) ClientStatus status,
			@PageableDefault(size = 20, sort = "createdAt", direction = Sort.Direction.DESC) Pageable pageable) {
		return service.list(q, status, pageable);
	}

	@GetMapping("/check-phone")
	@Operation(summary = "Verificar telefone", description = "Deteta duplicados antes do cadastro.")
	public PhoneCheckResponse checkPhone(@RequestParam String phone) {
		return service.checkPhone(phone);
	}

	@GetMapping("/{id}")
	@Operation(summary = "Obter cliente")
	public ClientResponse get(@PathVariable UUID id) {
		return service.get(id);
	}

	@PatchMapping("/{id}/status")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','COURIER')")
	@Operation(summary = "Alterar estado do cliente")
	public ClientResponse changeStatus(@PathVariable UUID id,
			@Valid @RequestBody UpdateClientStatusRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.changeStatus(id, request, actor, normalizeDeviceId(deviceId));
	}

	private String normalizeDeviceId(String deviceId) {
		return deviceId == null || deviceId.isBlank() ? "unknown" : deviceId.trim();
	}

}
