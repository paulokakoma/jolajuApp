package com.jolaju.backend.site;

import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;
import java.util.HexFormat;
import java.util.List;
import java.util.Locale;
import java.util.UUID;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.util.StringUtils;

import com.jolaju.backend.common.api.ApiException;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

/**
 * Pedidos de planos do site: emite a referência na PayGo e só marca o pedido
 * como pago quando a PayGo o confirma (webhook assinado, sempre conferido
 * com a consulta do estado, ou a verificação periódica).
 */
@Service
public class SiteOrderService {

	private static final Logger log = LoggerFactory.getLogger(SiteOrderService.class);

	/** Pedidos por IP numa hora (evita gerar referências em massa). */
	static final int ORDERS_PER_IP_PER_HOUR = 5;

	private final SiteOrderRepository orders;
	private final PaygoWebhookEventRepository webhookEvents;
	private final PaygoClient paygo;
	private final PaygoProperties properties;
	private final ObjectMapper mapper;

	public SiteOrderService(SiteOrderRepository orders, PaygoWebhookEventRepository webhookEvents,
			PaygoClient paygo, PaygoProperties properties, ObjectMapper mapper) {
		this.orders = orders;
		this.webhookEvents = webhookEvents;
		this.paygo = paygo;
		this.properties = properties;
		this.mapper = mapper;
	}

	public record PlanView(String code, String name, BigDecimal amount) {
	}

	/** {@code existing}: o telefone já tinha esta referência por pagar; nenhuma nova foi gerada. */
	public record OrderView(UUID id, String planCode, String planName, BigDecimal amount, String status,
			String entity, String referenceNumber, Instant expiresAt, Instant paidAt, Instant createdAt,
			boolean existing) {

		static OrderView from(SiteOrder o) {
			return from(o, false);
		}

		static OrderView from(SiteOrder o, boolean existing) {
			return new OrderView(o.getId(), o.getPlanCode(), o.getPlanName(), o.getAmount(), o.getStatus(),
					o.getEntity(), o.getReferenceNumber(), o.getExpiresAt(), o.getPaidAt(), o.getCreatedAt(),
					existing);
		}
	}

	public List<PlanView> plans() {
		return properties.getPlans().entrySet().stream()
				.filter(e -> !e.getValue().isHidden())
				.map(e -> new PlanView(e.getKey(), e.getValue().getName(), e.getValue().getAmount()))
				.toList();
	}

	public OrderView create(SiteOrderRequest request, String ip) {
		PaygoProperties.Plan plan = properties.getPlans().get(request.planCode());
		if (plan == null || !StringUtils.hasText(plan.getProductId()) || plan.getAmount() == null) {
			throw ApiException.badRequest("PLAN_NOT_FOUND", "Plano inexistente.");
		}
		Instant now = Instant.now();
		String phone = request.customerPhone().replaceAll("\\D", "");
		if (phone.startsWith("244") && phone.length() == 12) {
			phone = phone.substring(3);
		}
		// Um telefone com uma referência por pagar e ainda válida recebe essa
		// mesma referência; não se gera outra.
		var pending = orders.findFirstByCustomerPhoneAndStatusAndExpiresAtAfterOrderByCreatedAtDesc(phone,
				SiteOrder.PENDENTE, now);
		if (pending.isPresent()) {
			return OrderView.from(pending.get(), true);
		}
		if (orders.countByCreatedIpAndCreatedAtAfter(ip, now.minus(Duration.ofHours(1))) >= ORDERS_PER_IP_PER_HOUR) {
			throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "TOO_MANY_ORDERS",
					"Demasiados pedidos. Tente de novo mais tarde.");
		}
		SiteOrder order = new SiteOrder(UUID.randomUUID(), request.planCode(), plan.getName(), plan.getAmount(),
				request.customerName().trim(), null, null, phone, ip,
				now);
		orders.save(order);

		PaygoClient.Reference reference;
		try {
			reference = paygo.createReference(plan.getProductId(), order.getCustomerName(),
					properties.getCustomerEmail(), phone);
		}
		catch (ApiException exception) {
			order.settle(SiteOrder.FALHADO, Instant.now());
			orders.save(order);
			throw exception;
		}
		// O montante cobrado tem de ser o do plano (o produto na PayGo pode ter
		// sido alterado no painel).
		if (reference.amount() == null || reference.amount().compareTo(plan.getAmount()) != 0) {
			log.error("PayGo devolveu montante {} para o plano {} ({})", reference.amount(), request.planCode(),
					plan.getAmount());
			order.settle(SiteOrder.FALHADO, Instant.now());
			orders.save(order);
			throw new ApiException(HttpStatus.BAD_GATEWAY, "PAYGO_AMOUNT_MISMATCH",
					"Não foi possível gerar a referência. Contacte a Jolaju.");
		}
		order.referenceIssued(reference.paymentId(), reference.entity(), reference.referenceNumber(),
				reference.expiresAt(), Instant.now());
		orders.save(order);
		return OrderView.from(order);
	}

	public OrderView get(UUID id) {
		return orders.findById(id).map(OrderView::from)
				.orElseThrow(() -> ApiException.notFound("ORDER_NOT_FOUND", "Pedido não encontrado."));
	}

	/**
	 * Aviso da PayGo. Guarda-o sempre; com assinatura válida, confirma o
	 * estado na própria PayGo antes de mudar o pedido (o corpo do aviso nunca
	 * basta para marcar um pagamento).
	 */
	public boolean webhook(byte[] body, String signature) {
		boolean valid = signatureValid(body, signature);
		String raw = new String(body, StandardCharsets.UTF_8);
		String paymentId = paymentIdOf(raw);
		webhookEvents.save(new PaygoWebhookEvent(UUID.randomUUID(), valid, paymentId, raw, Instant.now()));
		if (!valid) {
			log.warn("Webhook da PayGo com assinatura inválida (pagamento {}).", paymentId);
			return false;
		}
		if (paymentId != null) {
			orders.findByPaygoPaymentId(paymentId).ifPresent(this::refresh);
		}
		return true;
	}

	/** Verificação de reserva: pedidos pendentes, de 2 em 2 minutos. */
	@Scheduled(fixedDelayString = "PT2M", initialDelayString = "PT1M")
	public void reconcile() {
		if (!paygo.configured()) {
			return;
		}
		for (SiteOrder order : orders.findTop100ByStatusOrderByCreatedAtAsc(SiteOrder.PENDENTE)) {
			try {
				refresh(order);
			}
			catch (RuntimeException exception) {
				log.warn("Não foi possível verificar o pedido {}: {}", order.getId(), exception.getMessage());
			}
		}
	}

	void refresh(SiteOrder order) {
		Instant now = Instant.now();
		if (order.getPaygoPaymentId() == null) {
			// Referência nunca emitida (a PayGo falhou a meio).
			if (order.getCreatedAt().isBefore(now.minus(Duration.ofMinutes(10)))) {
				order.settle(SiteOrder.FALHADO, now);
				orders.save(order);
			}
			return;
		}
		PaygoClient.Status status = paygo.status(order.getPaygoPaymentId());
		String next = switch (status.status() == null ? "" : status.status()) {
			case "completed" -> SiteOrder.PAGO;
			case "failed" -> SiteOrder.FALHADO;
			case "cancelled" -> SiteOrder.CANCELADO;
			default -> SiteOrder.PENDENTE;
		};
		if (SiteOrder.PAGO.equals(next)
				&& (status.amount() == null || status.amount().compareTo(order.getAmount()) != 0)) {
			log.error("Pedido {}: PayGo diz pago com montante {} (esperado {}).", order.getId(), status.amount(),
					order.getAmount());
			return;
		}
		// Uma hora de tolerância depois do prazo, para pagamentos no limite.
		if (SiteOrder.PENDENTE.equals(next) && order.getExpiresAt() != null
				&& order.getExpiresAt().plus(Duration.ofHours(1)).isBefore(now)) {
			next = SiteOrder.EXPIRADO;
		}
		if (order.settle(next, now)) {
			orders.save(order);
			log.info("Pedido {} ({}) passou a {}.", order.getId(), order.getPlanCode(), next);
		}
	}

	/** HMAC-SHA256 do corpo com o segredo; aceita hexadecimal ou base64, com ou sem "sha256=". */
	boolean signatureValid(byte[] body, String header) {
		String secret = properties.getWebhookSecret();
		if (!StringUtils.hasText(secret) || !StringUtils.hasText(header)) {
			return false;
		}
		byte[] expected;
		try {
			Mac mac = Mac.getInstance("HmacSHA256");
			mac.init(new SecretKeySpec(secret.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
			expected = mac.doFinal(body);
		}
		catch (java.security.GeneralSecurityException exception) {
			return false;
		}
		String given = header.trim();
		if (given.regionMatches(true, 0, "sha256=", 0, 7)) {
			given = given.substring(7);
		}
		byte[] decoded;
		try {
			decoded = given.matches("(?i)[0-9a-f]{64}") ? HexFormat.of().parseHex(given.toLowerCase(Locale.ROOT))
					: Base64.getDecoder().decode(given);
		}
		catch (IllegalArgumentException exception) {
			return false;
		}
		return MessageDigest.isEqual(expected, decoded);
	}

	/** O id do pagamento no aviso (o formato exato da PayGo ainda não é conhecido). */
	private String paymentIdOf(String raw) {
		try {
			JsonNode root = mapper.readTree(raw);
			for (JsonNode node : List.of(root, root.path("data"), root.path("payment"))) {
				for (String field : List.of("payment_id", "paymentId", "id")) {
					JsonNode value = node.path(field);
					if (value.isString() && value.asString().length() <= 60) {
						return value.asString();
					}
				}
			}
		}
		catch (RuntimeException exception) {
			// Corpo que não é JSON: fica guardado para diagnóstico.
		}
		return null;
	}
}
