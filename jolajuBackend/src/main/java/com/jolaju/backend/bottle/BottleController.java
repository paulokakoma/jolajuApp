package com.jolaju.backend.bottle;

import java.net.URI;
import java.util.List;
import java.util.UUID;

import com.jolaju.backend.bottle.dto.BottleBalanceResponse;
import com.jolaju.backend.bottle.dto.BottleCountRequest;
import com.jolaju.backend.bottle.dto.BottleCountResponse;
import com.jolaju.backend.bottle.dto.BottleMoveRequest;
import com.jolaju.backend.bottle.dto.BottleMoveResult;
import com.jolaju.backend.bottle.dto.BottleMovementResponse;
import com.jolaju.backend.bottle.dto.BottleOccurrenceResponse;
import com.jolaju.backend.bottle.dto.BottleResponse;
import com.jolaju.backend.bottle.dto.BottleTypeRequest;
import com.jolaju.backend.bottle.dto.BottleUpdateRequest;
import com.jolaju.backend.bottle.dto.BottleTypeResponse;
import com.jolaju.backend.bottle.dto.CollectUnidentifiedRequest;
import com.jolaju.backend.bottle.dto.ResolveOccurrenceRequest;
import com.jolaju.backend.bottle.dto.ReverseMovementRequest;
import com.jolaju.backend.bottle.dto.StockEntryRequest;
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
@RequestMapping("/api/v1/bottles")
@Tag(name = "Garrafões", description = "Catálogo, movimentos, saldos e reconciliação de garrafões")
@SecurityRequirement(name = "bearerAuth")
public class BottleController {

	private final BottleService service;

	public BottleController(BottleService service) {
		this.service = service;
	}

	@PostMapping("/types")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','WAREHOUSE')")
	@Operation(summary = "Criar tipo de garrafão")
	public ResponseEntity<BottleTypeResponse> createType(@Valid @RequestBody BottleTypeRequest request) {
		BottleTypeResponse created = service.createType(request);
		return ResponseEntity.created(URI.create("/api/v1/bottles/types/" + created.id())).body(created);
	}

	@PatchMapping("/types/{id}")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','WAREHOUSE')")
	@Operation(summary = "Atualizar tipo de garrafão")
	public BottleTypeResponse updateType(@PathVariable UUID id, @Valid @RequestBody BottleTypeRequest request) {
		return service.updateType(id, request);
	}

	@GetMapping("/types")
	@Operation(summary = "Listar tipos de garrafão")
	public List<BottleTypeResponse> listTypes() {
		return service.listTypes();
	}

	@GetMapping
	@Operation(summary = "Listar garrafões")
	public PageResponse<BottleResponse> list(@RequestParam(required = false) HolderType holderType,
			@RequestParam(required = false) UUID holderId, @RequestParam(required = false) String code,
			@PageableDefault(size = 20, sort = "createdAt", direction = Sort.Direction.DESC) Pageable pageable) {
		return service.listBottles(holderType, holderId, code, pageable);
	}

	@GetMapping("/{id}")
	@Operation(summary = "Obter garrafão")
	public BottleResponse get(@PathVariable UUID id) {
		return service.getBottle(id);
	}

	@PatchMapping("/{id}")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Alterar garrafão (código, tipo, condição)")
	public BottleResponse update(@PathVariable UUID id, @Valid @RequestBody BottleUpdateRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.updateBottle(id, request, actor, device(deviceId));
	}

	@DeleteMapping("/{id}")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Apagar garrafão (os movimentos ficam)")
	public ResponseEntity<Void> delete(@PathVariable UUID id, @AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		service.deleteBottle(id, actor, device(deviceId));
		return ResponseEntity.noContent().build();
	}

	@GetMapping("/{id}/movements")
	@Operation(summary = "Listar movimentos de um garrafão")
	public PageResponse<BottleMovementResponse> movements(@PathVariable UUID id,
			@PageableDefault(size = 20, sort = "occurredAt", direction = Sort.Direction.DESC) Pageable pageable) {
		return service.listMovements(id, pageable);
	}

	@GetMapping("/balances")
	@Operation(summary = "Consultar saldos de garrafões")
	public List<BottleBalanceResponse> balances() {
		return service.balances();
	}

	@PostMapping("/stock-entry")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','WAREHOUSE')")
	@Operation(summary = "Dar entrada de stock de garrafões")
	public List<BottleResponse> stockEntry(@Valid @RequestBody StockEntryRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.stockEntry(request, actor, device(deviceId));
	}

	@PostMapping("/move")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','WAREHOUSE','COURIER')")
	@Operation(summary = "Movimentar garrafões")
	public BottleMoveResult move(@Valid @RequestBody BottleMoveRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.move(request, actor, device(deviceId));
	}

	@PostMapping("/collect-unidentified")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','WAREHOUSE','COURIER')")
	@Operation(summary = "Registar recolha de garrafão sem código")
	public BottleOccurrenceResponse collectUnidentified(@Valid @RequestBody CollectUnidentifiedRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.collectUnidentified(request, actor, device(deviceId));
	}

	@PostMapping("/movements/{movementId}/reverse")
	@PreAuthorize("hasRole('ADMIN')")
	@Operation(summary = "Estornar movimento de garrafão")
	public BottleMovementResponse reverse(@PathVariable UUID movementId,
			@Valid @RequestBody ReverseMovementRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.reverseMovement(movementId, request.reason(), actor, device(deviceId));
	}

	@GetMapping("/occurrences")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','WAREHOUSE')")
	@Operation(summary = "Listar ocorrências de garrafões")
	public List<BottleOccurrenceResponse> occurrences(@RequestParam(required = false) BottleOccurrenceStatus status) {
		return service.listOccurrences(status);
	}

	@PostMapping("/occurrences/{id}/resolve")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','WAREHOUSE')")
	@Operation(summary = "Resolver ocorrência de garrafão")
	public BottleOccurrenceResponse resolveOccurrence(@PathVariable UUID id,
			@Valid @RequestBody ResolveOccurrenceRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor) {
		return service.resolveOccurrence(id, request.notes(), actor);
	}

	@PostMapping("/counts")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','WAREHOUSE')")
	@Operation(summary = "Registar contagem física de garrafões")
	public BottleCountResponse createCount(@Valid @RequestBody BottleCountRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor) {
		return service.createCount(request, actor);
	}

	private String device(String deviceId) {
		return deviceId == null || deviceId.isBlank() ? "unknown" : deviceId.trim();
	}
}
