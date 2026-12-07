package com.jolaju.backend.auth;

import com.jolaju.backend.auth.dto.LoginRequest;
import com.jolaju.backend.auth.dto.LogoutRequest;
import com.jolaju.backend.auth.dto.RefreshRequest;
import com.jolaju.backend.auth.dto.TokenResponse;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/auth")
@Tag(name = "Autenticação", description = "Login, renovação e revogação de sessão")
public class AuthController {

	private final AuthService authService;

	public AuthController(AuthService authService) {
		this.authService = authService;
	}

	@PostMapping("/login")
	@Operation(summary = "Iniciar sessão")
	public TokenResponse login(@Valid @RequestBody LoginRequest request,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceHeader,
			HttpServletRequest httpRequest) {
		String deviceId = resolveDeviceId(request.deviceId(), deviceHeader);
		return authService.login(new LoginRequest(request.username(), request.password(), deviceId),
				httpRequest.getRemoteAddr());
	}

	@PostMapping("/refresh")
	@Operation(summary = "Renovar tokens")
	public TokenResponse refresh(@Valid @RequestBody RefreshRequest request,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceHeader,
			HttpServletRequest httpRequest) {
		String deviceId = resolveDeviceId(request.deviceId(), deviceHeader);
		return authService.refresh(new RefreshRequest(request.refreshToken(), deviceId),
				httpRequest.getRemoteAddr());
	}

	@PostMapping("/logout")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	@Operation(summary = "Terminar sessão", description = "Revoga o token de renovação apresentado.")
	public void logout(@Valid @RequestBody LogoutRequest request) {
		authService.logout(request.refreshToken());
	}

	private String resolveDeviceId(String bodyDeviceId, String headerDeviceId) {
		if (bodyDeviceId != null && !bodyDeviceId.isBlank()) {
			return bodyDeviceId.trim();
		}
		if (headerDeviceId != null && !headerDeviceId.isBlank()) {
			return headerDeviceId.trim();
		}
		return "unknown";
	}

}
