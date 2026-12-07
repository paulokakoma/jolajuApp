package com.jolaju.backend.user;

import java.util.UUID;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "roles")
public class Role {

	@Id
	private UUID id;

	@Enumerated(EnumType.STRING)
	@Column(nullable = false, unique = true, length = 40)
	private RoleCode code;

	@Column(nullable = false, length = 80)
	private String name;

	protected Role() {
	}

	public Role(UUID id, RoleCode code, String name) {
		this.id = id;
		this.code = code;
		this.name = name;
	}

	public UUID getId() {
		return id;
	}

	public RoleCode getCode() {
		return code;
	}

	public String getName() {
		return name;
	}

}
