package com.jolaju.backend.sync;

import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.security.AuthenticatedUser;
import com.jolaju.backend.sync.dto.SyncPullResponse;
import com.jolaju.backend.sync.dto.SyncPushRequest;
import com.jolaju.backend.sync.dto.SyncPushResponse;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.util.StringUtils;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/sync")
@Tag(name = "Sincronização", description = "Push idempotente e pull incremental da outbox offline")
@SecurityRequirement(name = "bearerAuth")
@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE','WAREHOUSE','COURIER','OPERATOR')")
public class SyncController {

	private final SyncService service;

	public SyncController(SyncService service) {
		this.service = service;
	}

	@PostMapping("/push")
	@Operation(summary = "Enviar lote de eventos offline")
	public SyncPushResponse push(
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId,
			@Valid @RequestBody SyncPushRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor) {
		return service.push(deviceId, request, actor);
	}

	@GetMapping("/pull")
	@Operation(summary = "Receber alterações desde o cursor indicado")
	public SyncPullResponse pull(
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId,
			@RequestParam(required = false) String cursor,
			@RequestParam(required = false, defaultValue = "200") Integer limit,
			@AuthenticationPrincipal AuthenticatedUser actor) {
		return service.pull(deviceId, parseCursor(cursor), limit, actor);
	}

	private Long parseCursor(String cursor) {
		if (!StringUtils.hasText(cursor)) {
			return 0L;
		}
		try {
			return Long.parseLong(cursor.trim());
		}
		catch (NumberFormatException exception) {
			throw ApiException.badRequest("INVALID_CURSOR", "O cursor de sincronização é inválido.");
		}
	}
}
