package com.jolaju.backend.security;

import java.util.Set;
import java.util.UUID;

public record AuthenticatedUser(UUID id, String username, Set<String> roles) {

	public boolean hasRole(String role) {
		return roles.contains(role);
	}

	public boolean hasAnyRole(String... roleCodes) {
		for (String roleCode : roleCodes) {
			if (roles.contains(roleCode)) {
				return true;
			}
		}
		return false;
	}

}
