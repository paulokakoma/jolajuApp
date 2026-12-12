package com.jolaju.backend.user.dto;

import java.util.Set;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

public record CreateUserRequest(
		@NotBlank @Size(min = 3, max = 60) @Pattern(regexp = "^[A-Za-z0-9._-]+$",
				message = "Use apenas letras, números, ponto, hífen ou sublinhado.") String username,
		@NotBlank @Size(max = 160) String fullName,
		@Email @Size(max = 160) String email,
		@NotBlank @Size(min = 6, max = 100) String password,
		/** Ignorado: todas as contas criadas são de entregador. */
		Set<String> roles) {
}
