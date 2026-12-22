package com.jolaju.backend.client;

import java.util.Locale;

import com.fasterxml.jackson.annotation.JsonCreator;

/** Um cliente está ativo ou inativo. */
public enum ClientStatus {
	ATIVO,
	INATIVO;

	/** Aceita os estados antigos (PROSPECTO, INTERESSADO) das apps ainda por atualizar, como ATIVO. */
	@JsonCreator
	public static ClientStatus from(String code) {
		if (code == null || code.isBlank()) {
			return null;
		}
		return "INATIVO".equals(code.trim().toUpperCase(Locale.ROOT)) ? INATIVO : ATIVO;
	}
}
