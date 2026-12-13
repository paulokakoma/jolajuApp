package com.jolaju.backend.whatsapp;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.HexFormat;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.util.StringUtils;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Hidden;

/**
 * Webhook da WhatsApp Cloud API (Meta).
 * <ul>
 * <li>GET: verificação do endpoint (devolve {@code hub.challenge} se o token
 * coincidir com {@code JOLAJU_WHATSAPP_VERIFY_TOKEN});</li>
 * <li>POST: mensagens recebidas e estados de envio. Com
 * {@code JOLAJU_WHATSAPP_APP_SECRET} definido, a assinatura é validada.</li>
 * </ul>
 */
@Hidden
@RestController
@RequestMapping("/api/v1/whatsapp/webhook")
public class WhatsAppWebhookController {

	private static final Logger log = LoggerFactory.getLogger(WhatsAppWebhookController.class);

	private final String verifyToken;
	private final String appSecret;

	public WhatsAppWebhookController(@Value("${jolaju.whatsapp.verify-token:}") String verifyToken,
			@Value("${jolaju.whatsapp.app-secret:}") String appSecret) {
		this.verifyToken = verifyToken;
		this.appSecret = appSecret;
	}

	@GetMapping(produces = MediaType.TEXT_PLAIN_VALUE)
	public ResponseEntity<String> verify(@RequestParam(name = "hub.mode", required = false) String mode,
			@RequestParam(name = "hub.verify_token", required = false) String token,
			@RequestParam(name = "hub.challenge", required = false) String challenge) {
		if ("subscribe".equals(mode) && StringUtils.hasText(verifyToken) && verifyToken.equals(token)) {
			return ResponseEntity.ok(challenge == null ? "" : challenge);
		}
		return ResponseEntity.status(HttpStatus.FORBIDDEN).build();
	}

	@PostMapping
	public ResponseEntity<Void> receive(@RequestBody(required = false) String body,
			@RequestHeader(name = "X-Hub-Signature-256", required = false) String signature) {
		if (StringUtils.hasText(appSecret) && !validSignature(body == null ? "" : body, signature)) {
			return ResponseEntity.status(HttpStatus.FORBIDDEN).build();
		}
		// Por agora só regista; o tratamento das mensagens vem a seguir.
		log.info("Webhook WhatsApp recebido ({} bytes).", body == null ? 0 : body.length());
		return ResponseEntity.ok().build();
	}

	private boolean validSignature(String body, String header) {
		if (header == null || !header.startsWith("sha256=")) {
			return false;
		}
		try {
			Mac mac = Mac.getInstance("HmacSHA256");
			mac.init(new SecretKeySpec(appSecret.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
			byte[] expected = mac.doFinal(body.getBytes(StandardCharsets.UTF_8));
			byte[] given = HexFormat.of().parseHex(header.substring(7));
			return MessageDigest.isEqual(expected, given);
		}
		catch (Exception exception) {
			return false;
		}
	}
}
