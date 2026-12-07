package com.jolaju.backend.common.util;

import java.util.regex.Pattern;

public final class PhoneNormalizer {

	private static final Pattern ANGOLA_NUMBER = Pattern.compile("^\\+244\\d{9}$");

	private PhoneNormalizer() {
	}

	/**
	 * Normaliza números angolanos para o formato E.164: +244XXXXXXXXX.
	 */
	public static String normalize(String raw) {
		if (raw == null || raw.isBlank()) {
			throw new IllegalArgumentException("O telefone é obrigatório.");
		}

		String value = raw.replaceAll("[^0-9+]", "");

		if (value.startsWith("00")) {
			value = "+" + value.substring(2);
		}

		if (value.startsWith("+")) {
			if (!value.startsWith("+244")) {
				throw new IllegalArgumentException("O telefone deve ser um número angolano (+244).");
			}
			value = "+244" + value.substring(4);
		} else if (value.startsWith("244") && value.length() == 12) {
			value = "+" + value;
		} else if (value.startsWith("0") && value.length() == 10) {
			value = "+244" + value.substring(1);
		} else if (value.length() == 9) {
			value = "+244" + value;
		}

		if (!ANGOLA_NUMBER.matcher(value).matches()) {
			throw new IllegalArgumentException("Telefone inválido. Use, por exemplo, +244923456789.");
		}

		return value;
	}

}
