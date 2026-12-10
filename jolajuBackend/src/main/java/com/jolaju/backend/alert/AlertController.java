package com.jolaju.backend.alert;

import java.util.List;
import java.util.UUID;

import com.jolaju.backend.common.api.ReasonRequest;
import com.jolaju.backend.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/alerts")
@Tag(name = "Alertas", description = "Alertas de contas a pagar a vencer e vencidas")
@SecurityRequirement(name = "bearerAuth")
@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE')")
public class AlertController {

	private final AlertService service;

	public AlertController(AlertService service) {
		this.service = service;
	}

	@GetMapping
	@Operation(summary = "Listar alertas (por omissão, os não resolvidos; vencidas primeiro)")
	public List<AlertView> list(@RequestParam(defaultValue = "false") boolean includeResolved) {
		return service.list(includeResolved);
	}

	@PostMapping("/evaluate")
	@Operation(summary = "Reavaliar estados e alertas agora (também corre de hora a hora)")
	public List<AlertView> evaluate() {
		service.evaluateNow();
		return service.list(false);
	}

	@PostMapping("/{id}/read")
	@Operation(summary = "Marcar como lido (continua visível até a conta ser paga)")
	public AlertView read(@PathVariable UUID id, @AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.markRead(id, actor, deviceId);
	}

	@PostMapping("/{id}/silence")
	@Operation(summary = "Silenciar com justificação")
	public AlertView silence(@PathVariable UUID id, @Valid @RequestBody ReasonRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.silence(id, request.reason(), actor, deviceId);
	}
}
