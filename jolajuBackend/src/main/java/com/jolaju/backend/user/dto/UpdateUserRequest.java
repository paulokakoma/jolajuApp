package com.jolaju.backend.user.dto;

import java.util.Set;

import com.jolaju.backend.user.UserStatus;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.Size;

/** Campos opcionais: só os enviados são alterados. */
public record UpdateUserRequest(
		@Size(min = 1, max = 160) String fullName,
		@Email @Size(max = 160) String email,
		Set<String> roles,
		UserStatus status,
		@Size(min = 3, max = 60) String username) {
}
