package com.jolaju.backend.config;

import java.time.Duration;
import java.util.ArrayList;
import java.util.List;

import org.springframework.boot.context.properties.ConfigurationProperties;

@ConfigurationProperties(prefix = "jolaju")
public class JolajuProperties {

	private final Jwt jwt = new Jwt();
	private final BootstrapAdmin bootstrapAdmin = new BootstrapAdmin();
	private final BootstrapCourier bootstrapCourier = new BootstrapCourier();

	private final BootstrapOperator bootstrapOperator = new BootstrapOperator();
	private final Assignment assignment = new Assignment();
	private final Cors cors = new Cors();

	public Jwt getJwt() {
		return jwt;
	}

	public BootstrapAdmin getBootstrapAdmin() {
		return bootstrapAdmin;
	}

	public BootstrapCourier getBootstrapCourier() {
		return bootstrapCourier;
	}

	public BootstrapOperator getBootstrapOperator() {
		return bootstrapOperator;
	}

	public Assignment getAssignment() {
		return assignment;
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

	/**
	 * Conta de entregador criada no arranque. Só é criada se ainda não existir
	 * nenhum entregador: depois disso a gestão pode alterar nome e palavra-passe
	 * livremente, sem que o arranque reponha estes valores.
	 */
	public static class BootstrapCourier {

		private String username = "entregador";
		private String password = "entregador123";
		private String fullName = "Entregador Jolaju";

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

	/**
	 * Conta de operador criada no arranque para o cadastro porta-a-porta.
	 * Tal como o entregador, só é criada se ainda não existir nenhum operador:
	 * a gestão pode depois alterar nome e palavra-passe livremente.
	 */
	public static class BootstrapOperator {

		private String username = "lando";
		private String password = "lando123";
		private String fullName = "Lando Pedro";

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

	/** Política da atribuição diária de entregas por atribuir. */
	public static class Assignment {

		/** Cron Spring (6 campos: segundo minuto hora dia mês semana). */
		private String cron = "0 0 7 * * *";
		/** Fuso usado pelo cron e para determinar o "dia de hoje". */
		private String zone = "Africa/Luanda";
		/**
		 * Override opcional do destinatário. Vazio (por omissão) escolhe o
		 * primeiro entregador ativo — a conta criada no arranque, mesmo que a
		 * gestão tenha mudado o nome de acesso.
		 */
		private String defaultCourierUsername = "";

		public String getCron() {
			return cron;
		}

		public void setCron(String cron) {
			this.cron = cron;
		}

		public String getZone() {
			return zone;
		}

		public void setZone(String zone) {
			this.zone = zone;
		}

		public String getDefaultCourierUsername() {
			return defaultCourierUsername;
		}

		public void setDefaultCourierUsername(String defaultCourierUsername) {
			this.defaultCourierUsername = defaultCourierUsername;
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
