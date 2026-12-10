package com.jolaju.backend.report;

import java.time.LocalDate;
import java.time.format.DateTimeFormatter;
import java.util.LinkedHashMap;
import java.util.Map;

import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.event.EventRecorder;
import com.jolaju.backend.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * `GET /reports/{tipo}` (JSON) e `GET /exports/{tipo}.csv|pdf` com os mesmos
 * filtros. Cada exportação gera o evento REPORT_EXPORTED (ator, filtros, data).
 * Tipos: deliveries, financial, payables, clients, bottles.
 */
@RestController
@Tag(name = "Relatórios", description = "Relatórios e exportações CSV/PDF")
@SecurityRequirement(name = "bearerAuth")
@PreAuthorize("hasAnyRole('ADMIN','MANAGER','FINANCE','WAREHOUSE')")
public class ReportController {

	private final ReportService service;
	private final ReportExporter exporter;
	private final EventRecorder eventRecorder;

	public ReportController(ReportService service, ReportExporter exporter, EventRecorder eventRecorder) {
		this.service = service;
		this.exporter = exporter;
		this.eventRecorder = eventRecorder;
	}

	@GetMapping("/api/v1/reports/{kind}")
	@Operation(summary = "Relatório em JSON")
	public ReportTable report(@PathVariable String kind,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
			@RequestParam(required = false) String status, @AuthenticationPrincipal AuthenticatedUser actor) {
		ReportService.Kind k = ReportService.kind(kind);
		requireAccess(k, actor);
		return service.build(k, from, to, status);
	}

	@GetMapping("/api/v1/exports/{file}")
	@Operation(summary = "Exportar relatório (ex.: deliveries.csv, financial.pdf)")
	public ResponseEntity<byte[]> export(@PathVariable String file,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
			@RequestParam(required = false) String status, @AuthenticationPrincipal AuthenticatedUser actor,
			@RequestHeader(value = "X-Device-Id", required = false) String deviceId) {
		int dot = file.lastIndexOf('.');
		if (dot < 1) {
			throw ApiException.badRequest("FORMAT_REQUIRED", "Indique o formato: .csv ou .pdf");
		}
		ReportService.Kind kind = ReportService.kind(file.substring(0, dot));
		requireAccess(kind, actor);
		String format = file.substring(dot + 1).toLowerCase();
		ReportTable table = service.build(kind, from, to, status);
		byte[] body;
		MediaType type;
		switch (format) {
			case "csv" -> {
				body = exporter.csv(table);
				type = new MediaType("text", "csv", java.nio.charset.StandardCharsets.UTF_8);
			}
			case "pdf" -> {
				body = exporter.pdf(table);
				type = MediaType.APPLICATION_PDF;
			}
			default -> throw ApiException.badRequest("UNSUPPORTED_FORMAT", "Formato não suportado: " + format);
		}
		Map<String, Object> filters = new LinkedHashMap<>();
		filters.put("report", kind.name());
		filters.put("format", format);
		if (from != null) filters.put("from", from.toString());
		if (to != null) filters.put("to", to.toString());
		if (status != null) filters.put("status", status);
		eventRecorder.record("REPORT_EXPORTED", "REPORT", java.util.UUID.randomUUID(), actor, deviceId, filters);

		String name = "jolaju-" + kind.name().toLowerCase() + "-"
				+ LocalDate.now().format(DateTimeFormatter.BASIC_ISO_DATE) + "." + format;
		return ResponseEntity.ok()
				.contentType(type)
				.header(HttpHeaders.CONTENT_DISPOSITION, ContentDisposition.attachment().filename(name).build().toString())
				.body(body);
	}

	/** Financeiro e contas: ADMIN/MANAGER/FINANCE. Armazém só vê garrafões e entregas. */
	private static void requireAccess(ReportService.Kind kind, AuthenticatedUser actor) {
		boolean finance = kind == ReportService.Kind.FINANCIAL || kind == ReportService.Kind.PAYABLES;
		if (finance && (actor == null || !actor.hasAnyRole("ADMIN", "MANAGER", "FINANCE"))) {
			throw ApiException.forbidden("FORBIDDEN", "Sem acesso a relatórios financeiros.");
		}
		if (kind == ReportService.Kind.CLIENTS && (actor == null || !actor.hasAnyRole("ADMIN", "MANAGER"))) {
			throw ApiException.forbidden("FORBIDDEN", "Sem acesso ao relatório de clientes.");
		}
	}
}
