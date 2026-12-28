package com.jolaju.backend.user;

import java.time.Instant;
import java.util.HashSet;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.FetchType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.JoinTable;
import jakarta.persistence.ManyToMany;
import jakarta.persistence.Table;
import jakarta.persistence.Version;

@Entity
@Table(name = "users")
public class User {

	@Id
	private UUID id;

	@Column(nullable = false, unique = true, length = 60)
	private String username;

	@Column(unique = true, length = 160)
	private String email;

	@Column(name = "password_hash", nullable = false, length = 100)
	private String passwordHash;

	@Column(name = "password_copy", length = 255)
	private String passwordCopy;

	@Column(name = "full_name", nullable = false, length = 160)
	private String fullName;

	@Enumerated(EnumType.STRING)
	@Column(nullable = false, length = 20)
	private UserStatus status;

	@ManyToMany(fetch = FetchType.EAGER)
	@JoinTable(name = "user_roles",
			joinColumns = @JoinColumn(name = "user_id"),
			inverseJoinColumns = @JoinColumn(name = "role_id"))
	private Set<Role> roles = new HashSet<>();

	@Column(name = "created_at", nullable = false)
	private Instant createdAt;

	@Column(name = "updated_at", nullable = false)
	private Instant updatedAt;

	@Version
	@Column(nullable = false)
	private long version;

	protected User() {
	}

	public User(UUID id, String username, String email, String passwordHash, String fullName,
			Set<Role> roles, Instant createdAt) {
		this.id = id;
		this.username = username;
		this.email = email;
		this.passwordHash = passwordHash;
		this.fullName = fullName;
		this.status = UserStatus.ACTIVE;
		this.roles = new HashSet<>(roles);
		this.createdAt = createdAt;
		this.updatedAt = createdAt;
	}

	public static User create(String username, String email, String passwordHash, String fullName,
			Set<Role> roles) {
		Instant now = Instant.now();
		return new User(UUID.randomUUID(), username, email, passwordHash, fullName, roles, now);
	}

	public boolean isActive() {
		return status == UserStatus.ACTIVE;
	}

	public Set<String> roleCodes() {
		return roles.stream().map(role -> role.getCode().name()).collect(Collectors.toUnmodifiableSet());
	}

	public UUID getId() {
		return id;
	}

	public String getUsername() {
		return username;
	}

	public String getEmail() {
		return email;
	}

	public String getPasswordHash() {
		return passwordHash;
	}

	public String getFullName() {
		return fullName;
	}

	public UserStatus getStatus() {
		return status;
	}

	public Set<Role> getRoles() {
		return roles;
	}

	public Instant getCreatedAt() {
		return createdAt;
	}

	public Instant getUpdatedAt() {
		return updatedAt;
	}

	public void touch() {
		this.updatedAt = Instant.now();
	}

	public void rename(String fullName) {
		this.fullName = fullName;
		touch();
	}

	public void changeUsername(String username) {
		this.username = username;
		touch();
	}

	public void changeEmail(String email) {
		this.email = email;
		touch();
	}

	public void changePassword(String passwordHash) {
		this.passwordHash = passwordHash;
		touch();
	}

	/** Cópia cifrada da palavra-passe (ver {@link PasswordVault}). */
	public String getPasswordCopy() {
		return passwordCopy;
	}

	public void keepPasswordCopy(String sealed) {
		this.passwordCopy = sealed;
	}

	public void changeStatus(UserStatus status) {
		this.status = status;
		touch();
	}

	public void replaceRoles(Set<Role> roles) {
		this.roles.clear();
		this.roles.addAll(roles);
		touch();
	}

}
