package com.jolaju.backend.site;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Pedido de um plano feito no site: só o nome e o telefone de quem compra. */
public record SiteOrderRequest(
		@NotBlank @Size(max = 40) String planCode,
		@NotBlank @Size(min = 3, max = 120) String customerName,
		@NotBlank @Pattern(regexp = "^(\\+?244)?\\s*9\\d{2}\\s*\\d{3}\\s*\\d{3}$",
				message = "Telefone angolano inválido.") String customerPhone) {
}
