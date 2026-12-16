package com.jolaju.backend.setup;

import java.util.List;
import java.util.Map;

import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.config.JolajuProperties;
import com.jolaju.backend.user.RoleCode;
import com.jolaju.backend.user.User;
import com.jolaju.backend.user.UserRepository;
import io.swagger.v3.oas.annotations.Operation;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import org.springframework.http.ResponseEntity;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * Configuração inicial (onboarding): enquanto o gestor tiver a senha inicial
 * do servidor, a primeira instalação define o utilizador e a senha do gestor.
 * Depois disso fica fechada.
 */
@RestController
@RequestMapping("/api/v1/setup")
public class SetupController {

	private final UserRepository users;
	private final PasswordEncoder encoder;
	private final JolajuProperties properties;

	public SetupController(UserRepository users, PasswordEncoder encoder, JolajuProperties properties) {
		this.users = users;
		this.encoder = encoder;
		this.properties = properties;
	}

	public record SetupRequest(
			@NotBlank @Size(min = 2, max = 120) String fullName,
			@NotBlank @Size(min = 3, max = 60) @Pattern(regexp = "^[A-Za-z0-9._-]+$",
					message = "Use apenas letras, números, ponto, hífen ou sublinhado.") String username,
			@NotBlank @Size(min = 8, max = 120) String password) {
	}

	@GetMapping
	@Operation(summary = "Se o servidor já foi configurado")
	@Transactional(readOnly = true)
	public Map<String, Object> status() {
		return Map.of("configured", pendingAdmin() == null);
	}

	@PostMapping
	@Operation(summary = "Configuração inicial: utilizador e senha do gestor")
	@Transactional
	public ResponseEntity<Void> setup(@Valid @RequestBody SetupRequest request) {
		User admin = pendingAdmin();
		if (admin == null) {
			throw ApiException.conflict("ALREADY_CONFIGURED", "Este servidor já foi configurado.");
		}
		String username = request.username().trim().toLowerCase();
		if (!username.equalsIgnoreCase(admin.getUsername()) && users.existsByUsernameIgnoreCase(username)) {
			throw ApiException.conflict("USERNAME_TAKEN", "Esse nome de utilizador já existe.");
		}
		if (request.password().equals(properties.getBootstrapAdmin().getPassword())) {
			throw ApiException.badRequest("WEAK_PASSWORD", "Escolha uma senha diferente da inicial.");
		}
		admin.changeUsername(username);
		admin.rename(request.fullName().trim());
		admin.changePassword(encoder.encode(request.password()));
		users.save(admin);
		return ResponseEntity.noContent().build();
	}

	/** O gestor que ainda tem a senha inicial do servidor, se houver. */
	private User pendingAdmin() {
		String initial = properties.getBootstrapAdmin().getPassword();
		List<User> admins = users.findByRole(RoleCode.ADMIN);
		for (User u : admins) {
			if (u.isActive() && encoder.matches(initial, u.getPasswordHash())) {
				return u;
			}
		}
		return null;
	}
}
