package com.jolaju.backend.config;

import java.time.Duration;
import java.util.ArrayList;
import java.util.List;

import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties(prefix = "jolaju")
public class JolajuProperties {

	private final Jwt jwt = new Jwt();
	private final BootstrapAdmin bootstrapAdmin = new BootstrapAdmin();
	private final Cors cors = new Cors();

	public Jwt getJwt() {
		return jwt;
	}

	public BootstrapAdmin getBootstrapAdmin() {
		return bootstrapAdmin;
	}

	public Cors getCors() {
		return cors;
	}

	public static class Jwt {

		private String secret;
		private String issuer = "jolaju";
		private Duration accessTokenTtl = Duration.ofMinutes(15);
		private Duration refreshTokenTtl = Duration.ofDays(30);

		public String getSecret() {
			return secret;
		}

		public void setSecret(String secret) {
			this.secret = secret;
		}

		public String getIssuer() {
			return issuer;
		}

		public void setIssuer(String issuer) {
			this.issuer = issuer;
		}

		public Duration getAccessTokenTtl() {
			return accessTokenTtl;
		}

		public void setAccessTokenTtl(Duration accessTokenTtl) {
			this.accessTokenTtl = accessTokenTtl;
		}

		public Duration getRefreshTokenTtl() {
			return refreshTokenTtl;
		}

		public void setRefreshTokenTtl(Duration refreshTokenTtl) {
			this.refreshTokenTtl = refreshTokenTtl;
		}

	}

	public static class BootstrapAdmin {

		private String username = "admin";
		private String password = "admin123";
		private String fullName = "Administrador";

		public String getUsername() {
			return username;
		}

		public void setUsername(String username) {
			this.username = username;
		}

		public String getPassword() {
			return password;
		}

		public void setPassword(String password) {
			this.password = password;
		}

		public String getFullName() {
			return fullName;
		}

		public void setFullName(String fullName) {
			this.fullName = fullName;
		}

	}

	public static class Cors {

		private List<String> allowedOriginPatterns = new ArrayList<>(List.of("*"));

		public List<String> getAllowedOriginPatterns() {
			return allowedOriginPatterns;
		}

		public void setAllowedOriginPatterns(List<String> allowedOriginPatterns) {
			this.allowedOriginPatterns = allowedOriginPatterns;
		}

	}

}
