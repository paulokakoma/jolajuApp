package com.jolaju.backend.user;

import java.util.Set;
import java.util.UUID;

public record UserSummary(
		UUID id,
		String username,
		String fullName,
		String email,
		Set<String> roles) {

	public static UserSummary from(User user) {
		return new UserSummary(user.getId(), user.getUsername(), user.getFullName(), user.getEmail(),
				user.roleCodes());
	}

}
