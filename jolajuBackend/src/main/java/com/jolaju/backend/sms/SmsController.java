package com.jolaju.backend.sms;

import java.util.List;
import java.util.Map;
import java.util.UUID;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/sms")
@Tag(name = "SMS", description = "Mensagens SMS aos clientes (MIMO)")
@SecurityRequirement(name = "bearerAuth")
@PreAuthorize("hasAnyRole('ADMIN','MANAGER','OPERATOR')")
public class SmsController {

	private final SmsService service;

	public SmsController(SmsService service) {
		this.service = service;
	}

	@GetMapping
	@Operation(summary = "SMS enviados (de um cliente, ou os mais recentes)")
	public List<Map<String, Object>> list(@RequestParam(required = false) UUID clientId) {
		return service.list(clientId).stream().map(SmsService::view).toList();
	}
}
