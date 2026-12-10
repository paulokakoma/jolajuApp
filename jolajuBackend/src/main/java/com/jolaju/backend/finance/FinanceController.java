package com.jolaju.backend.finance;

import java.net.URI;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

import com.jolaju.backend.common.api.PageResponse;
import com.jolaju.backend.common.api.ReasonRequest;
import com.jolaju.backend.finance.dto.FinanceCategoryRequest;
import com.jolaju.backend.finance.dto.FinanceCategoryResponse;
import com.jolaju.backend.finance.dto.FinanceCategoryUpdateRequest;
import com.jolaju.backend.finance.dto.FinanceMovementRequest;
import com.jolaju.backend.finance.dto.FinanceMovementResponse;
import com.jolaju.backend.finance.dto.FinanceSummaryResponse;
import com.jolaju.backend.finance.dto.PayOccurrenceRequest;
import com.jolaju.backend.finance.dto.PayOccurrenceResponse;
import com.jolaju.backend.finance.dto.PayableDetailResponse;
import com.jolaju.backend.finance.dto.PayableOccurrenceResponse;
import com.jolaju.backend.finance.dto.PayableRequest;
import com.jolaju.backend.finance.dto.PayableResponse;
import com.jolaju.backend.finance.dto.ReverseFinanceMovementRequest;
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
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/finance")
@Tag(name = "Financeiro", description = "Categorias, movimentos, contas a pagar e resumo")
@SecurityRequirement(name = "bearerAuth")
public class FinanceController {

	private final FinanceService service;

	public FinanceController(FinanceService service) {
		this.service = service;
	}

	// ---------------------------------------------------------------- categorias

	@PostMapping("/categories")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Criar categoria financeira")
	public ResponseEntity<FinanceCategoryResponse> createCategory(
			@Valid @RequestBody FinanceCategoryRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		FinanceCategoryResponse created = service.createCategory(request, actor, device(deviceId));
		return ResponseEntity.created(URI.create("/api/v1/finance/categories/" + created.id())).body(created);
	}

	@GetMapping("/categories")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE')")
	@Operation(summary = "Listar categorias financeiras")
	public List<FinanceCategoryResponse> listCategories(@RequestParam(required = false) MovementType type,
			@RequestParam(required = false) Boolean active) {
		return service.listCategories(type, active);
	}

	@PatchMapping("/categories/{id}")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Atualizar categoria financeira")
	public FinanceCategoryResponse updateCategory(@PathVariable UUID id,
			@Valid @RequestBody FinanceCategoryUpdateRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.updateCategory(id, request, actor, device(deviceId));
	}

	// ---------------------------------------------------------------- movimentos

	@PostMapping("/movements")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE','COURIER')")
	@Operation(summary = "Registar movimento financeiro")
	public ResponseEntity<FinanceMovementResponse> createMovement(
			@Valid @RequestBody FinanceMovementRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		FinanceMovementResponse created = service.createMovement(request, actor, device(deviceId));
		return ResponseEntity.created(URI.create("/api/v1/finance/movements/" + created.id())).body(created);
	}

	@GetMapping("/movements")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE')")
	@Operation(summary = "Listar movimentos financeiros")
	public PageResponse<FinanceMovementResponse> listMovements(
			@RequestParam(required = false) MovementType type,
			@RequestParam(required = false) UUID categoryId,
			@RequestParam(required = false) UUID clientId,
			@RequestParam(required = false) UUID deliveryId,
			@RequestParam(required = false) UUID payableId,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant from,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant to,
			@RequestParam(required = false) String q,
			@PageableDefault(size = 20, sort = "occurredAt", direction = Sort.Direction.DESC) Pageable pageable) {
		return service.listMovements(type, categoryId, clientId, deliveryId, payableId, from, to, q, pageable);
	}

	@GetMapping("/movements/{id}")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE')")
	@Operation(summary = "Obter movimento financeiro")
	public FinanceMovementResponse getMovement(@PathVariable UUID id) {
		return service.getMovement(id);
	}

	@PostMapping("/movements/{id}/reverse")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Estornar movimento financeiro")
	public ResponseEntity<FinanceMovementResponse> reverseMovement(@PathVariable UUID id,
			@Valid @RequestBody ReverseFinanceMovementRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		FinanceMovementResponse created = service.reverseMovement(id, request, actor, device(deviceId));
		return ResponseEntity.created(URI.create("/api/v1/finance/movements/" + created.id())).body(created);
	}

	// ---------------------------------------------------------------- contas a pagar

	@PostMapping("/payables")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Criar conta a pagar")
	public ResponseEntity<PayableDetailResponse> createPayable(@Valid @RequestBody PayableRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		PayableDetailResponse created = service.createPayable(request, actor, device(deviceId));
		return ResponseEntity.created(URI.create("/api/v1/finance/payables/" + created.payable().id()))
				.body(created);
	}

	@GetMapping("/payables")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE')")
	@Operation(summary = "Listar contas a pagar")
	public PageResponse<PayableResponse> listPayables(
			@RequestParam(required = false) PayableOccurrenceStatus status,
			@RequestParam(required = false) UUID responsibleUserId,
			@RequestParam(required = false) PayableType type,
			@RequestParam(required = false) String q,
			@RequestParam(required = false) Boolean active,
			@PageableDefault(size = 20, sort = "createdAt", direction = Sort.Direction.DESC) Pageable pageable) {
		return service.listPayables(status, responsibleUserId, type, q, active, pageable);
	}

	@GetMapping("/payables/{id}")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE')")
	@Operation(summary = "Obter conta a pagar com ocorrências")
	public PayableDetailResponse getPayable(@PathVariable UUID id) {
		return service.getPayable(id);
	}

	@PatchMapping("/payables/{id}")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Atualizar conta a pagar")
	public PayableDetailResponse updatePayable(@PathVariable UUID id,
			@Valid @RequestBody PayableRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.updatePayable(id, request, actor, device(deviceId));
	}

	@PostMapping("/payables/{id}/cancel")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Cancelar conta a pagar")
	public PayableResponse cancelPayable(@PathVariable UUID id, @Valid @RequestBody ReasonRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.cancelPayable(id, request.reason(), actor, device(deviceId));
	}

	@GetMapping("/payables/{id}/occurrences")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE')")
	@Operation(summary = "Listar ocorrências de uma conta a pagar")
	public List<PayableOccurrenceResponse> listOccurrences(@PathVariable UUID id,
			@RequestParam(required = false) PayableOccurrenceStatus status,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
		return service.listOccurrences(id, status, from, to);
	}

	@GetMapping("/payable-occurrences")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE')")
	@Operation(summary = "Listar prestações de todas as contas (por omissão, as em aberto)")
	public List<FinanceService.OpenOccurrenceView> listAllOccurrences(
			@RequestParam(required = false) List<PayableOccurrenceStatus> status) {
		return service.listAllOccurrences(status);
	}

	@PostMapping("/payable-occurrences/{id}/pay")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE')")
	@Operation(summary = "Pagar ocorrência de conta a pagar")
	public ResponseEntity<PayOccurrenceResponse> payOccurrence(@PathVariable UUID id,
			@Valid @RequestBody PayOccurrenceRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		PayOccurrenceResponse paid = service.payOccurrence(id, request, actor, device(deviceId));
		return ResponseEntity.created(URI.create("/api/v1/finance/movements/" + paid.movement().id())).body(paid);
	}

	@PostMapping("/payable-occurrences/{id}/cancel")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
	@Operation(summary = "Cancelar ocorrência de conta a pagar")
	public PayableOccurrenceResponse cancelOccurrence(@PathVariable UUID id,
			@Valid @RequestBody ReasonRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.cancelOccurrence(id, request.reason(), actor, device(deviceId));
	}

	// ---------------------------------------------------------------- resumo

	@GetMapping("/summary")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE')")
	@Operation(summary = "Resumo financeiro do período")
	public FinanceSummaryResponse summary(
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant from,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE_TIME) Instant to) {
		return service.summary(from, to);
	}

	private String device(String deviceId) {
		return deviceId == null || deviceId.isBlank() ? "unknown" : deviceId.trim();
	}
}
