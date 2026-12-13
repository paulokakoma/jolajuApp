package com.jolaju.backend.subscription;

import java.util.List;
import java.util.UUID;

import com.jolaju.backend.security.AuthenticatedUser;
import com.jolaju.backend.subscription.SubscriptionDtos.EndRequest;
import com.jolaju.backend.subscription.SubscriptionDtos.ExtraRequest;
import com.jolaju.backend.subscription.SubscriptionDtos.PlanRequest;
import com.jolaju.backend.subscription.SubscriptionDtos.PlanResponse;
import com.jolaju.backend.subscription.SubscriptionDtos.PromotionRequest;
import com.jolaju.backend.subscription.SubscriptionDtos.PromotionResponse;
import com.jolaju.backend.subscription.SubscriptionDtos.SubscribeRequest;
import com.jolaju.backend.subscription.SubscriptionDtos.SubscriptionResponse;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1")
@Tag(name = "Subscrições", description = "Planos mensais, promoções e subscrições dos clientes")
@SecurityRequirement(name = "bearerAuth")
@PreAuthorize("hasAnyRole('ADMIN','MANAGER')")
public class SubscriptionController {

	private final SubscriptionService service;

	public SubscriptionController(SubscriptionService service) {
		this.service = service;
	}

	@GetMapping("/plans")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE','OPERATOR')")
	@Operation(summary = "Listar planos")
	public List<PlanResponse> plans() { return service.listPlans(); }

	@PostMapping("/plans")
	@Operation(summary = "Criar plano")
	public PlanResponse createPlan(@Valid @RequestBody PlanRequest request) { return service.savePlan(null, request); }

	@PutMapping("/plans/{id}")
	@Operation(summary = "Atualizar plano")
	public PlanResponse updatePlan(@PathVariable UUID id, @Valid @RequestBody PlanRequest request) {
		return service.savePlan(id, request);
	}

	@GetMapping("/promotions")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE','OPERATOR')")
	@Operation(summary = "Listar promoções")
	public List<PromotionResponse> promotions() { return service.listPromotions(); }

	@PostMapping("/promotions")
	@Operation(summary = "Criar promoção")
	public PromotionResponse createPromotion(@Valid @RequestBody PromotionRequest request) {
		return service.savePromotion(null, request);
	}

	@PutMapping("/promotions/{id}")
	@Operation(summary = "Atualizar promoção")
	public PromotionResponse updatePromotion(@PathVariable UUID id, @Valid @RequestBody PromotionRequest request) {
		return service.savePromotion(id, request);
	}

	@GetMapping("/subscriptions")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE','OPERATOR')")
	@Operation(summary = "Subscrições de um cliente (ou de todos)")
	public List<SubscriptionResponse> list(@RequestParam(required = false) UUID clientId) { return service.listByClient(clientId); }

	@PostMapping("/subscriptions")
	@Operation(summary = "Subscrever um plano (gera as entregas do ciclo)")
	public SubscriptionResponse subscribe(@Valid @RequestBody SubscribeRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.subscribe(request, actor, deviceId);
	}

	@PostMapping("/subscriptions/{id}/end")
	@Operation(summary = "Terminar a subscrição (cancela as entregas futuras)")
	public SubscriptionResponse end(@PathVariable UUID id, @Valid @RequestBody EndRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.end(id, request, actor, deviceId);
	}

	@PostMapping("/subscriptions/{id}/extra")
	@Operation(summary = "Registar uma entrega extra")
	public SubscriptionResponse extra(@PathVariable UUID id, @Valid @RequestBody ExtraRequest request,
			@AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		return service.extra(id, request, actor, deviceId);
	}
}
