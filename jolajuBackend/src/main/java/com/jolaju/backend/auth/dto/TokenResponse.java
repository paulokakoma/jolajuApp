package com.jolaju.backend.auth.dto;

import com.jolaju.backend.user.UserSummary;

public record TokenResponse(
		String accessToken,
		String refreshToken,
		String tokenType,
		long expiresIn,
		UserSummary user) {
}
