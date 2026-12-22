package com.jolaju.backend.site;

import java.math.BigDecimal;
import java.util.LinkedHashMap;
import java.util.Map;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * PayGo (pagamento por referência Multicaixa). A chave da API e o segredo
 * dos webhooks só existem como segredos do servidor ({@code PAYGO_API_KEY},
 * {@code PAYGO_WEBHOOK_SECRET}); os planos à venda no site ligam um código
 * ao produto criado na PayGo.
 */
@ConfigurationProperties(prefix = "jolaju.paygo")
public class PaygoProperties {

	private String baseUrl = "https://rouxavcvorjiwhpjhsye.supabase.co/functions/v1/api-v1";
	private String apiKey = "";
	private String webhookSecret = "";
	/** A PayGo exige um email em cada pagamento; o site só pede nome e telefone. */
	private String customerEmail = "pagamentos@jolaju.shop";
	private final Map<String, Plan> plans = new LinkedHashMap<>();

	public String getBaseUrl() { return baseUrl; }
	public void setBaseUrl(String baseUrl) { this.baseUrl = baseUrl; }
	public String getApiKey() { return apiKey; }
	public void setApiKey(String apiKey) { this.apiKey = apiKey; }
	public String getWebhookSecret() { return webhookSecret; }
	public void setWebhookSecret(String webhookSecret) { this.webhookSecret = webhookSecret; }
	public String getCustomerEmail() { return customerEmail; }
	public void setCustomerEmail(String customerEmail) { this.customerEmail = customerEmail; }
	public Map<String, Plan> getPlans() { return plans; }

	public static class Plan {
		private String name;
		private String productId;
		private BigDecimal amount;
		/** Planos de teste não aparecem na lista pública. */
		private boolean hidden;

		public String getName() { return name; }
		public void setName(String name) { this.name = name; }
		public String getProductId() { return productId; }
		public void setProductId(String productId) { this.productId = productId; }
		public BigDecimal getAmount() { return amount; }
		public void setAmount(BigDecimal amount) { this.amount = amount; }
		public boolean isHidden() { return hidden; }
		public void setHidden(boolean hidden) { this.hidden = hidden; }
	}
}
