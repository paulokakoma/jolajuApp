package com.jolaju.backend.user;

import java.net.URI;
import java.util.List;
import java.util.UUID;

import com.jolaju.backend.security.AuthenticatedUser;
import com.jolaju.backend.user.dto.CreateUserRequest;
import com.jolaju.backend.user.dto.ResetPasswordRequest;
import com.jolaju.backend.user.dto.UpdateUserRequest;
import com.jolaju.backend.user.dto.UserView;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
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
@RequestMapping("/api/v1/users")
@Tag(name = "Utilizadores", description = "Gestão de contas (entregadores, gestores, financeiro, armazém)")
@SecurityRequirement(name = "bearerAuth")
public class UserAdminController {

	private final UserAdminService service;

	public UserAdminController(UserAdminService service) {
		this.service = service;
	}

	@GetMapping
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE','WAREHOUSE')")
	@Operation(summary = "Listar utilizadores (filtro opcional por perfil, ex.: COURIER)")
	public List<UserView> list(@RequestParam(required = false) String role) {
		return service.list(role);
	}

	@PostMapping
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Criar utilizador")
	public ResponseEntity<UserView> create(@Valid @RequestBody CreateUserRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		UserView created = service.create(request, actor, deviceId);
		return ResponseEntity.created(URI.create("/api/v1/users/" + created.id())).body(created);
	}

	@PatchMapping("/{id}")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Alterar nome, email, perfis ou estado")
	public UserView update(@PathVariable UUID id, @Valid @RequestBody UpdateUserRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.update(id, request, actor, deviceId);
	}

	@PostMapping("/{id}/password")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Definir nova palavra-passe")
	public ResponseEntity<Void> resetPassword(@PathVariable UUID id, @Valid @RequestBody ResetPasswordRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		service.resetPassword(id, request.password(), actor, deviceId);
		return ResponseEntity.noContent().build();
	}

	@GetMapping("/{id}/password")
	@PreAuthorize("hasRole('ADMIN')")
	@Operation(summary = "Ver a palavra-passe de uma conta de entregador ou operador (só o gestor)")
	public java.util.Map<String, String> revealPassword(@PathVariable UUID id,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return java.util.Map.of("password", service.revealPassword(id, actor, deviceId));
	}

	@DeleteMapping("/{id}")
	@PreAuthorize("hasRole('ADMIN')")
	@Operation(summary = "Apagar de vez uma conta de entregador ou operador")
	public ResponseEntity<Void> delete(@PathVariable UUID id,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		service.delete(id, actor, deviceId);
		return ResponseEntity.noContent().build();
	}
}
