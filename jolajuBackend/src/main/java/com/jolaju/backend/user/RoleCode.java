package com.jolaju.backend.user;

public enum RoleCode {

	ADMIN("Administrador"),
	MANAGER("Gestor"),
	FINANCE("Financeiro"),
	WAREHOUSE("Armazém"),
	COURIER("Entregador");

	private final String displayName;

	RoleCode(String displayName) {
		this.displayName = displayName;
	}

	public String displayName() {
		return displayName;
	}

}
