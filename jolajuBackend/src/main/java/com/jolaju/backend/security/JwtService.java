package com.jolaju.backend.security;

import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import java.util.Date;
import java.util.List;
import java.util.Set;
import java.util.UUID;

import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.config.JolajuProperties;
import com.jolaju.backend.user.User;
import com.nimbusds.jose.JOSEException;
import com.nimbusds.jose.JOSEObjectType;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.JWSSigner;
import com.nimbusds.jose.JWSVerifier;
import com.nimbusds.jose.crypto.MACSigner;
import com.nimbusds.jose.crypto.MACVerifier;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import org.springframework.stereotype.Service;

import java.text.ParseException;

@Service
public class JwtService {

	private final byte[] secret;
	private final String issuer;
	private final Duration accessTokenTtl;

	public JwtService(JolajuProperties properties) {
		this.secret = properties.getJwt().getSecret().getBytes(StandardCharsets.UTF_8);
		this.issuer = properties.getJwt().getIssuer();
		this.accessTokenTtl = properties.getJwt().getAccessTokenTtl();

		if (secret.length < 32) {
			throw new IllegalStateException("JOLAJU_JWT_SECRET deve ter pelo menos 32 caracteres.");
		}
	}

	public AccessToken createAccessToken(User user) {
		Instant now = Instant.now();
		Instant expiresAt = now.plus(accessTokenTtl);

		try {
			JWSHeader header = new JWSHeader.Builder(JWSAlgorithm.HS256)
					.type(JOSEObjectType.JWT)
					.build();

			JWTClaimsSet claims = new JWTClaimsSet.Builder()
					.issuer(issuer)
					.subject(user.getId().toString())
					.jwtID(UUID.randomUUID().toString())
					.issueTime(Date.from(now))
					.expirationTime(Date.from(expiresAt))
					.claim("preferred_username", user.getUsername())
					.claim("roles", List.copyOf(user.roleCodes()))
					.build();

			SignedJWT jwt = new SignedJWT(header, claims);
			JWSSigner signer = new MACSigner(secret);
			jwt.sign(signer);

			return new AccessToken(jwt.serialize(), expiresAt);
		}
		catch (JOSEException exception) {
			throw new IllegalStateException("Não foi possível criar o token de acesso.", exception);
		}
	}

	public TokenClaims parse(String token) {
		try {
			SignedJWT jwt = SignedJWT.parse(token);
			JWSVerifier verifier = new MACVerifier(secret);
			if (!jwt.verify(verifier)) {
				throw ApiException.unauthorized("INVALID_TOKEN", "Token inválido.");
			}

			JWTClaimsSet claims = jwt.getJWTClaimsSet();
			if (!issuer.equals(claims.getIssuer())) {
				throw ApiException.unauthorized("INVALID_TOKEN", "Token inválido.");
			}

			Date expiration = claims.getExpirationTime();
			if (expiration == null || expiration.toInstant().isBefore(Instant.now())) {
				throw ApiException.unauthorized("EXPIRED_TOKEN", "Token expirado.");
			}

			List<String> roles = claims.getStringListClaim("roles");
			return new TokenClaims(
					UUID.fromString(claims.getSubject()),
					claims.getStringClaim("preferred_username"),
					roles == null ? Set.of() : Set.copyOf(roles),
					expiration.toInstant(),
					claims.getJWTID());
		}
		catch (ParseException | JOSEException exception) {
			throw ApiException.unauthorized("INVALID_TOKEN", "Token inválido.");
		}
		catch (IllegalArgumentException exception) {
			throw ApiException.unauthorized("INVALID_TOKEN", "Token inválido.");
		}
	}

	public record AccessToken(String value, Instant expiresAt) {
	}

	public record TokenClaims(
			UUID userId,
			String username,
			Set<String> roles,
			Instant expiresAt,
			String tokenId) {
	}

}
