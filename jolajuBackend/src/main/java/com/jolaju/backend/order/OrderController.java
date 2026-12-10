package com.jolaju.backend.order;
import java.net.URI;
import java.util.UUID;
import com.jolaju.backend.common.api.PageResponse;
import com.jolaju.backend.order.dto.OrderRequest;
import com.jolaju.backend.order.dto.OrderResponse;
import com.jolaju.backend.order.dto.OrderStatusRequest;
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
import org.springframework.web.bind.annotation.*;
@RestController
@RequestMapping("/api/v1/orders")
@Tag(name = "Encomendas")
@SecurityRequirement(name = "bearerAuth")
public class OrderController {
	private final OrderService service;
	public OrderController(OrderService service) { this.service = service; }
	@PostMapping @PreAuthorize("hasAnyRole('ADMIN','MANAGER')") @Operation(summary = "Criar encomenda")
	public ResponseEntity<OrderResponse> create(@Valid @RequestBody OrderRequest request, @AuthenticationPrincipal AuthenticatedUser actor, @RequestHeader(value="X-Device-Id", required=false) String deviceId) {
		OrderResponse created = service.create(request, actor, device(deviceId));
		return ResponseEntity.created(URI.create("/api/v1/orders/" + created.id())).body(created);
	}
	@GetMapping @Operation(summary = "Listar encomendas")
	public PageResponse<OrderResponse> list(@PageableDefault(size=20, sort="createdAt", direction=Sort.Direction.DESC) Pageable pageable) { return service.list(pageable); }
	@GetMapping("/{id}") @Operation(summary = "Obter encomenda")
	public OrderResponse get(@PathVariable UUID id) { return service.get(id); }
	@PatchMapping("/{id}/status") @PreAuthorize("hasAnyRole('ADMIN','MANAGER')") @Operation(summary = "Alterar estado da encomenda")
	public OrderResponse changeStatus(@PathVariable UUID id, @Valid @RequestBody OrderStatusRequest request, @AuthenticationPrincipal AuthenticatedUser actor, @RequestHeader(value="X-Device-Id", required=false) String deviceId) {
		return service.changeStatus(id, request, actor, device(deviceId));
	}
	private String device(String d) { return d == null || d.isBlank() ? "unknown" : d.trim(); }
}
