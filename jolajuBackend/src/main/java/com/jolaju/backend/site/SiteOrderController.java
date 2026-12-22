package com.jolaju.backend.site;

import java.util.List;
import java.util.UUID;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.util.StringUtils;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * Site jolaju.shop: planos, pedidos com referência Multicaixa e o aviso de
 * pagamento da PayGo. Planos, pedidos e webhook são públicos; a lista de
 * pedidos é só da gestão.
 */
@RestController
public class SiteOrderController {

	private final SiteOrderService service;

	public SiteOrderController(SiteOrderService service) {
		this.service = service;
	}

	@GetMapping("/api/v1/site/plans")
	public List<SiteOrderService.PlanView> plans() {
		return service.plans();
	}

	@PostMapping("/api/v1/site/orders")
	@ResponseStatus(HttpStatus.CREATED)
	public SiteOrderService.OrderView create(@Valid @RequestBody SiteOrderRequest request,
			HttpServletRequest http) {
		return service.create(request, clientIp(http));
	}

	@GetMapping("/api/v1/site/orders/{id}")
	public SiteOrderService.OrderView get(@PathVariable UUID id) {
		return service.get(id);
	}

	@GetMapping("/api/v1/site/admin/orders")
	@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE')")
	public List<SiteOrderService.AdminOrderView> recent() {
		return service.recent();
	}

	@PostMapping("/api/v1/webhooks/paygo")
	public ResponseEntity<Void> webhook(@RequestBody byte[] body,
			@RequestHeader(value = "X-Webhook-Signature", required = false) String signature) {
		return service.webhook(body, signature) ? ResponseEntity.ok().build()
				: ResponseEntity.status(HttpStatus.UNAUTHORIZED).build();
	}

	/** O Fly passa o IP real do cliente em Fly-Client-IP. */
	private static String clientIp(HttpServletRequest http) {
		String fly = http.getHeader("Fly-Client-IP");
		String ip = StringUtils.hasText(fly) ? fly.trim() : http.getRemoteAddr();
		return ip.length() > 64 ? ip.substring(0, 64) : ip;
	}
}
