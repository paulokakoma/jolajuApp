package com.jolaju.backend.auth;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Instant;
import java.util.Base64;
import java.util.HexFormat;
import java.util.UUID;

import com.jolaju.backend.auth.dto.LoginRequest;
import com.jolaju.backend.auth.dto.RefreshRequest;
import com.jolaju.backend.auth.dto.TokenResponse;
import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.config.JolajuProperties;
import com.jolaju.backend.security.JwtService;
import com.jolaju.backend.user.RefreshToken;
import com.jolaju.backend.user.RefreshTokenRepository;
import com.jolaju.backend.user.User;
import com.jolaju.backend.user.UserRepository;
import com.jolaju.backend.user.UserSummary;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AuthService {

	private final UserRepository userRepository;
	private final RefreshTokenRepository refreshTokenRepository;
	private final PasswordEncoder passwordEncoder;
	private final JwtService jwtService;
	private final JolajuProperties properties;
	private final SecureRandom secureRandom = new SecureRandom();

	public AuthService(UserRepository userRepository, RefreshTokenRepository refreshTokenRepository,
			PasswordEncoder passwordEncoder, JwtService jwtService, JolajuProperties properties) {
		this.userRepository = userRepository;
		this.refreshTokenRepository = refreshTokenRepository;
		this.passwordEncoder = passwordEncoder;
		this.jwtService = jwtService;
		this.properties = properties;
	}

	@Transactional
	public TokenResponse login(LoginRequest request, String ipAddress) {
		User user = userRepository.findByUsernameIgnoreCase(request.username().trim())
				.orElseThrow(this::invalidCredentials);

		if (!user.isActive() || !passwordEncoder.matches(request.password(), user.getPasswordHash())) {
			throw invalidCredentials();
		}

		return issueTokens(user, request.deviceId(), ipAddress);
	}

	@Transactional
	public TokenResponse refresh(RefreshRequest request, String ipAddress) {
		String hash = sha256(request.refreshToken());
		RefreshToken current = refreshTokenRepository.findByTokenHash(hash)
				.orElseThrow(() -> ApiException.unauthorized("INVALID_REFRESH_TOKEN",
						"Token de renovação inválido."));

		if (!current.isActive()) {
			throw ApiException.unauthorized("INVALID_REFRESH_TOKEN", "Token de renovação inválido ou expirado.");
		}

		User user = current.getUser();
		if (!user.isActive()) {
			throw ApiException.unauthorized("USER_DISABLED", "O utilizador está desativado.");
		}

		current.revoke();
		refreshTokenRepository.save(current);

		return issueTokens(user, request.deviceId(), ipAddress);
	}

	@Transactional
	public void logout(String refreshToken) {
		refreshTokenRepository.findByTokenHash(sha256(refreshToken)).ifPresent(token -> {
			token.revoke();
			refreshTokenRepository.save(token);
		});
	}

	private TokenResponse issueTokens(User user, String deviceId, String ipAddress) {
		JwtService.AccessToken accessToken = jwtService.createAccessToken(user);
		String rawRefreshToken = generateRefreshToken();
		Instant refreshExpiresAt = Instant.now().plus(properties.getJwt().getRefreshTokenTtl());

		RefreshToken refreshToken = new RefreshToken(
				UUID.randomUUID(),
				user,
				sha256(rawRefreshToken),
				refreshExpiresAt,
				deviceId,
				ipAddress);
		refreshTokenRepository.save(refreshToken);

		return new TokenResponse(
				accessToken.value(),
				rawRefreshToken,
				"Bearer",
				properties.getJwt().getAccessTokenTtl().toSeconds(),
				UserSummary.from(user));
	}

	private String generateRefreshToken() {
		byte[] bytes = new byte[32];
		secureRandom.nextBytes(bytes);
		return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
	}

	private String sha256(String value) {
		try {
			MessageDigest digest = MessageDigest.getInstance("SHA-256");
			return HexFormat.of().formatHex(digest.digest(value.getBytes(StandardCharsets.UTF_8)));
		}
		catch (NoSuchAlgorithmException exception) {
			throw new IllegalStateException("SHA-256 indisponível.", exception);
		}
	}

	private ApiException invalidCredentials() {
		return ApiException.unauthorized("INVALID_CREDENTIALS", "Utilizador ou palavra-passe inválidos.");
	}

}
