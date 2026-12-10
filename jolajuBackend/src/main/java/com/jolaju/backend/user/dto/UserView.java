package com.jolaju.backend.user.dto;

import java.time.Instant;
import java.util.Set;
import java.util.UUID;

import com.jolaju.backend.user.User;
import com.jolaju.backend.user.UserStatus;

/** Utilizador tal como aparece na gestão (sem dados de autenticação). */
public record UserView(UUID id, String username, String fullName, String email, Set<String> roles,
		UserStatus status, Instant createdAt, Instant updatedAt) {

	public static UserView from(User user) {
		return new UserView(user.getId(), user.getUsername(), user.getFullName(), user.getEmail(),
				user.roleCodes(), user.getStatus(), user.getCreatedAt(), user.getUpdatedAt());
	}
}
