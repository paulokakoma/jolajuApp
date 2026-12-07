package com.jolaju.backend.user;

import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/me")
@Tag(name = "Utilizador", description = "Dados da sessão atual")
@SecurityRequirement(name = "bearerAuth")
public class UserController {

	private final UserRepository userRepository;

	public UserController(UserRepository userRepository) {
		this.userRepository = userRepository;
	}

	@GetMapping
	@Operation(summary = "Obter utilizador autenticado")
	public UserSummary me(@AuthenticationPrincipal AuthenticatedUser actor) {
		User user = userRepository.findById(actor.id())
				.orElseThrow(() -> ApiException.unauthorized("USER_NOT_FOUND", "Utilizador não encontrado."));
		return UserSummary.from(user);
	}

}
