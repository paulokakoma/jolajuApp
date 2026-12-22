package com.jolaju.backend.site;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Pedido de um plano feito no site. */
public record SiteOrderRequest(
		@NotBlank @Size(max = 40) String planCode,
		@NotBlank @Size(min = 3, max = 120) String customerName,
		@NotBlank @Size(min = 2, max = 160) String companyName,
		@NotBlank @Email @Size(max = 160) String customerEmail,
		@NotBlank @Pattern(regexp = "^(\\+?244)?\\s*9\\d{2}\\s*\\d{3}\\s*\\d{3}$",
				message = "Telefone angolano inválido.") String customerPhone) {
}
