package com.jolaju.backend.delivery;

import java.net.URI;
import java.time.Instant;
import java.util.UUID;

import com.jolaju.backend.common.api.PageResponse;
import com.jolaju.backend.delivery.dto.AssignCourierRequest;
import com.jolaju.backend.delivery.dto.DeliveryCompleteRequest;
import com.jolaju.backend.delivery.dto.DeliveryFailRequest;
import com.jolaju.backend.delivery.dto.DeliveryOccurrenceRequest;
import com.jolaju.backend.delivery.dto.DeliveryOccurrenceResponse;
import com.jolaju.backend.delivery.dto.DeliveryRequest;
import com.jolaju.backend.delivery.dto.DeliveryRescheduleRequest;
import com.jolaju.backend.delivery.dto.DeliveryResponse;
import com.jolaju.backend.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Sort;
import org.springframework.data.web.PageableDefault;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ResponseEntity;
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
@RequestMapping("/api/v1/deliveries")
@Tag(name = "Entregas", description = "Atribuição, execução, ocorrências e conclusão de entregas")
@SecurityRequirement(name = "bearerAuth")
public class DeliveryController {

	private final DeliveryService service;

	public DeliveryController(DeliveryService service) {
		this.service = service;
	}

	@PostMapping
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Criar entrega para uma encomenda")
	public ResponseEntity<DeliveryResponse> create(@Valid @RequestBody DeliveryRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		DeliveryResponse created = service.create(request, actor, device(deviceId));
		return ResponseEntity.created(URI.create("/api/v1/deliveries/" + created.id())).body(created);
	}

	@GetMapping
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE','WAREHOUSE','COURIER')")
	@Operation(summary = "Listar entregas")
	public PageResponse<DeliveryResponse> list(
			@RequestParam(required = false) DeliveryStatus status,
			@RequestParam(required = false) UUID courierId,
			@RequestParam(required = false) UUID clientId,
			@RequestParam(required = false) UUID orderId,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant dateFrom,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant dateTo,
			@PageableDefault(size = 20, sort = "createdAt", direction = Sort.Direction.DESC) Pageable pageable,
			@AuthenticationPrincipal AuthenticatedUser actor) {
		return service.list(status, courierId, clientId, orderId, dateFrom, dateTo, pageable, actor);
	}

	@GetMapping("/{id}")
	@Operation(summary = "Obter entrega")
	public DeliveryResponse get(@PathVariable UUID id, @AuthenticationPrincipal AuthenticatedUser actor) {
		return service.get(id, actor);
	}

	@PostMapping("/{id}/assign")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Atribuir entregador")
	public DeliveryResponse assign(@PathVariable UUID id, @Valid @RequestBody AssignCourierRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.assignCourier(id, request, actor, device(deviceId));
	}

	@PostMapping("/{id}/start")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','COURIER')")
	@Operation(summary = "Iniciar entrega")
	public DeliveryResponse start(@PathVariable UUID id, @AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.start(id, actor, device(deviceId));
	}

	@PostMapping("/{id}/complete")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','COURIER')")
	@Operation(summary = "Concluir entrega, total ou parcialmente")
	public DeliveryResponse complete(@PathVariable UUID id,
			@Valid @RequestBody(required = false) DeliveryCompleteRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.complete(id, request, actor, device(deviceId));
	}

	@PostMapping("/{id}/fail")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','COURIER')")
	@Operation(summary = "Registar falha de entrega")
	public DeliveryResponse fail(@PathVariable UUID id, @Valid @RequestBody DeliveryFailRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.fail(id, request, actor, device(deviceId));
	}

	@PostMapping("/{id}/reschedule")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','COURIER')")
	@Operation(summary = "Remarcar entrega")
	public DeliveryResponse reschedule(@PathVariable UUID id,
			@Valid @RequestBody DeliveryRescheduleRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.reschedule(id, request, actor, device(deviceId));
	}

	@PostMapping("/{id}/cancel")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Cancelar entrega")
	public DeliveryResponse cancel(@PathVariable UUID id,
			@Valid @RequestBody com.jolaju.backend.common.api.ReasonRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.cancel(id, request.reason(), actor, device(deviceId));
	}

	@PostMapping("/{id}/occurrences")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','COURIER')")
	@Operation(summary = "Registar ocorrência na entrega")
	public ResponseEntity<DeliveryOccurrenceResponse> addOccurrence(@PathVariable UUID id,
			@Valid @RequestBody DeliveryOccurrenceRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		DeliveryOccurrenceResponse created = service.addOccurrence(id, request, actor, device(deviceId));
		return ResponseEntity.created(URI.create("/api/v1/deliveries/" + id + "/occurrences/" + created.id()))
				.body(created);
	}

	private String device(String deviceId) {
		return deviceId == null || deviceId.isBlank() ? "unknown" : deviceId.trim();
	}
}
