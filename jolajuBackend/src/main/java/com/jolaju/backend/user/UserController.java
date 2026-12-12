package com.jolaju.backend.user;

import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/me")
@Tag(name = "Utilizador", description = "Dados da sessão atual")
@SecurityRequirement(name = "bearerAuth")
public class UserController {

	private final UserRepository userRepository;
	private final PasswordEncoder passwordEncoder;

	public UserController(UserRepository userRepository, PasswordEncoder passwordEncoder) {
		this.userRepository = userRepository;
		this.passwordEncoder = passwordEncoder;
	}

	public record UpdateMeRequest(@NotBlank @Size(max = 160) String fullName) {
	}

	public record ChangePasswordRequest(@NotBlank String currentPassword,
			@NotBlank @Size(min = 6, max = 100) String newPassword) {
	}

	@GetMapping
	@Operation(summary = "Obter utilizador autenticado")
	public UserSummary me(@AuthenticationPrincipal AuthenticatedUser actor) {
		return UserSummary.from(current(actor));
	}

	@PatchMapping
	@Transactional
	@Operation(summary = "Alterar o nome do utilizador autenticado")
	public UserSummary update(@AuthenticationPrincipal AuthenticatedUser actor,
			@Valid @RequestBody UpdateMeRequest request) {
		User user = current(actor);
		user.rename(request.fullName().trim());
		return UserSummary.from(userRepository.save(user));
	}

	@PostMapping("/password")
	@Transactional
	@Operation(summary = "Alterar a palavra-passe do utilizador autenticado")
	public ResponseEntity<Void> changePassword(@AuthenticationPrincipal AuthenticatedUser actor,
			@Valid @RequestBody ChangePasswordRequest request) {
		User user = current(actor);
		if (!passwordEncoder.matches(request.currentPassword(), user.getPasswordHash())) {
			throw ApiException.badRequest("WRONG_PASSWORD", "A palavra-passe atual está incorreta.");
		}
		user.changePassword(passwordEncoder.encode(request.newPassword()));
		userRepository.save(user);
		return ResponseEntity.noContent().build();
	}

	private User current(AuthenticatedUser actor) {
		return userRepository.findById(actor.id())
				.orElseThrow(() -> ApiException.unauthorized("USER_NOT_FOUND", "Utilizador não encontrado."));
	}

}
