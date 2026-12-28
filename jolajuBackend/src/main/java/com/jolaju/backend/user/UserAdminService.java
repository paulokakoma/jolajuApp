package com.jolaju.backend.user;

import java.util.Comparator;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.event.EventRecorder;
import com.jolaju.backend.security.AuthenticatedUser;
import com.jolaju.backend.sync.SyncChangeRecorder;
import com.jolaju.backend.user.dto.CreateUserRequest;
import com.jolaju.backend.user.dto.UpdateUserRequest;
import com.jolaju.backend.user.dto.UserView;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Gestão das contas dos entregadores. O sistema tem um único gestor (o
 * administrador criado no arranque): só se criam e alteram contas com o
 * perfil {@code COURIER}. Cada alteração é auditada e publicada no change
 * feed como {@code USER}.
 */
@Service
public class UserAdminService {

	private final UserRepository userRepository;
	private final RoleRepository roleRepository;
	private final PasswordEncoder passwordEncoder;
	private final EventRecorder eventRecorder;
	private final SyncChangeRecorder changeRecorder;
	private final JdbcTemplate jdbc;
	private final PasswordVault passwordVault;

	/** Colunas que guardam quem fez o registo; ao apagar a conta ficam sem autor. */
	private static final List<String> AUTHOR_COLUMNS = List.of(
			"clients.registered_by", "bottle_counts.created_by", "bottle_counts.closed_by",
			"bottle_occurrences.reported_by", "bottle_occurrences.resolved_by", "orders.created_by",
			"deliveries.courier_id", "delivery_occurrences.reported_by",
			"finance_movements.responsible_id", "payables.responsible_id");

	public UserAdminService(UserRepository userRepository, RoleRepository roleRepository,
			PasswordEncoder passwordEncoder, EventRecorder eventRecorder, SyncChangeRecorder changeRecorder,
			JdbcTemplate jdbc, PasswordVault passwordVault) {
		this.userRepository = userRepository;
		this.roleRepository = roleRepository;
		this.passwordEncoder = passwordEncoder;
		this.eventRecorder = eventRecorder;
		this.changeRecorder = changeRecorder;
		this.jdbc = jdbc;
		this.passwordVault = passwordVault;
	}

	@Transactional(readOnly = true)
	public List<UserView> list(String role) {
		RoleCode filter = role == null || role.isBlank() ? null : roleCode(role);
		return userRepository.findAll().stream()
				.filter(u -> filter == null || u.roleCodes().contains(filter.name()))
				.sorted(Comparator.comparing(User::getFullName, String.CASE_INSENSITIVE_ORDER))
				.map(UserView::from)
				.toList();
	}

	@Transactional
	public UserView create(CreateUserRequest request, AuthenticatedUser actor, String deviceId) {
		return create(null, request, actor, deviceId);
	}

	/** Com o id gerado no dispositivo (conta criada offline na gestão). */
	@Transactional
	public UserView create(UUID id, CreateUserRequest request, AuthenticatedUser actor, String deviceId) {
		if (id != null) {
			User existing = userRepository.findById(id).orElse(null);
			if (existing != null) {
				return UserView.from(existing);
			}
		}
		String username = request.username().trim().toLowerCase(Locale.ROOT);
		if (userRepository.findByUsernameIgnoreCase(username).isPresent()) {
			throw ApiException.conflict("USERNAME_TAKEN", "Já existe um utilizador com este nome de acesso.");
		}
		// Só existem contas de entregador; o perfil pedido é ignorado.
		// Contas de entregador (por omissão) ou de operador.
		boolean operator = request.roles() != null && request.roles().stream()
				.anyMatch(r -> RoleCode.OPERATOR.name().equalsIgnoreCase(r));
		requireRoleFree(operator ? RoleCode.OPERATOR : RoleCode.COURIER, null);
		Set<Role> roles = new HashSet<>(Set.of(operator ? role(RoleCode.OPERATOR) : courierRole()));
		User user = id == null
				? User.create(username, blankToNull(request.email()),
						passwordEncoder.encode(request.password()), request.fullName().trim(), roles)
				: new User(id, username, blankToNull(request.email()), passwordEncoder.encode(request.password()),
						request.fullName().trim(), roles, java.time.Instant.now());
		user.keepPasswordCopy(passwordVault.seal(request.password()));
		userRepository.save(user);
		publish("USER_CREATED", "CREATED", user, actor, deviceId,
				Map.of("username", username, "roles", user.roleCodes()));
		return UserView.from(user);
	}

	@Transactional
	public UserView update(UUID id, UpdateUserRequest request, AuthenticatedUser actor, String deviceId) {
		User user = findCourier(id);
		if (request.fullName() != null) {
			user.rename(request.fullName().trim());
		}
		if (request.email() != null) {
			user.changeEmail(blankToNull(request.email()));
		}
		if (request.username() != null && !request.username().isBlank()) {
			String username = request.username().trim().toLowerCase(Locale.ROOT);
			if (!username.matches("^[a-z0-9._-]{3,60}$")) {
				throw ApiException.badRequest("INVALID_USERNAME",
						"Use apenas letras, números, ponto, hífen ou sublinhado (3 a 60).");
			}
			userRepository.findByUsernameIgnoreCase(username)
					.filter(other -> !other.getId().equals(id))
					.ifPresent(other -> {
						throw ApiException.conflict("USERNAME_TAKEN", "Já existe um utilizador com este nome de acesso.");
					});
			user.changeUsername(username);
		}
		// Só se troca entre Entregador e Operador.
		if (request.roles() != null && !request.roles().isEmpty()) {
			boolean operator = request.roles().stream().anyMatch(r -> RoleCode.OPERATOR.name().equalsIgnoreCase(r));
			requireRoleFree(operator ? RoleCode.OPERATOR : RoleCode.COURIER, id);
			user.replaceRoles(new HashSet<>(Set.of(operator ? role(RoleCode.OPERATOR) : courierRole())));
		}
		if (request.status() != null) {
			if (actor != null && actor.id().equals(id) && request.status() != UserStatus.ACTIVE) {
				throw ApiException.badRequest("CANNOT_DISABLE_SELF", "Não pode desativar a sua própria conta.");
			}
			user.changeStatus(request.status());
		}
		userRepository.save(user);
		publish("USER_UPDATED", "UPDATED", user, actor, deviceId,
				Map.of("status", user.getStatus().name(), "roles", user.roleCodes()));
		return UserView.from(user);
	}

	@Transactional
	public void resetPassword(UUID id, String password, AuthenticatedUser actor, String deviceId) {
		User user = findCourier(id);
		user.changePassword(passwordEncoder.encode(password));
		user.keepPasswordCopy(passwordVault.seal(password));
		userRepository.save(user);
		eventRecorder.record("USER_PASSWORD_RESET", "USER", id, actor, deviceId, Map.of("userId", id));
	}

	/** A palavra-passe de uma conta de entregador ou operador, para o gestor. */
	@Transactional
	public String revealPassword(UUID id, AuthenticatedUser actor, String deviceId) {
		User user = findCourier(id);
		String password = passwordVault.open(user.getPasswordCopy());
		if (password == null) {
			throw ApiException.notFound("PASSWORD_UNKNOWN",
					"Esta palavra-passe foi definida antes de se poder ver. Defina uma nova.");
		}
		eventRecorder.record("USER_PASSWORD_VIEWED", "USER", id, actor, deviceId, Map.of("userId", id));
		return password;
	}

	/**
	 * Apaga de vez uma conta de entregador ou operador. Os registos que ela
	 * fez (clientes, encomendas, movimentos…) mantêm-se, mas ficam sem autor.
	 * As apps recebem a conta como desativada antes de ela desaparecer.
	 */
	@Transactional
	public void delete(UUID id, AuthenticatedUser actor, String deviceId) {
		User user = findCourier(id);
		if (actor != null && actor.id().equals(id)) {
			throw ApiException.badRequest("CANNOT_DELETE_SELF", "Não pode apagar a sua própria conta.");
		}
		user.changeStatus(UserStatus.DISABLED);
		userRepository.save(user);
		publish("USER_DELETED", "UPDATED", user, actor, deviceId, Map.of("username", user.getUsername()));
		for (String column : AUTHOR_COLUMNS) {
			String[] parts = column.split("\\.");
			jdbc.update("update " + parts[0] + " set " + parts[1] + " = null where " + parts[1] + " = ?", id);
		}
		userRepository.delete(user);
		userRepository.flush();
	}

	/** Só existe uma conta de entregador e uma de operador. */
	private void requireRoleFree(RoleCode code, UUID except) {
		boolean taken = userRepository.findByRole(code).stream()
				.anyMatch(u -> !u.getId().equals(except) && !u.roleCodes().contains(RoleCode.ADMIN.name()));
		if (taken) {
			throw ApiException.conflict("ROLE_TAKEN", code == RoleCode.OPERATOR
					? "Já existe uma conta de operador. Altere-a ou apague-a."
					: "Já existe uma conta de entregador. Altere-a ou apague-a.");
		}
	}

	private void publish(String eventType, String operation, User user, AuthenticatedUser actor,
			String deviceId, Map<String, Object> payload) {
		eventRecorder.record(eventType, "USER", user.getId(), actor, deviceId, new java.util.LinkedHashMap<>(payload));
		changeRecorder.record("USER", user.getId(), operation, UserView.from(user),
				actor == null ? null : actor.id(), deviceId);
	}

	private Role role(RoleCode code) {
		return roleRepository.findByCode(code)
				.orElseThrow(() -> new IllegalStateException("Perfil " + code + " não encontrado."));
	}

	private Role courierRole() {
		return roleRepository.findByCode(RoleCode.COURIER)
				.orElseThrow(() -> new IllegalStateException("Perfil COURIER não encontrado."));
	}

	/** Só as contas de entregador ou operador (sem administrador) se alteram aqui. */
	private User findCourier(UUID id) {
		User user = find(id);
		boolean managed = user.roleCodes().contains(RoleCode.COURIER.name())
				|| user.roleCodes().contains(RoleCode.OPERATOR.name());
		if (!managed || user.roleCodes().contains(RoleCode.ADMIN.name())) {
			throw ApiException.forbidden("COURIER_ONLY", "Só é possível alterar contas de entregadores e operadores.");
		}
		return user;
	}

	private static RoleCode roleCode(String code) {
		try {
			return RoleCode.valueOf(code.trim().toUpperCase(Locale.ROOT));
		}
		catch (IllegalArgumentException exception) {
			throw ApiException.badRequest("INVALID_ROLE", "Perfil inexistente: " + code);
		}
	}

	private User find(UUID id) {
		return userRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("USER_NOT_FOUND", "Utilizador não encontrado."));
	}

	private static String blankToNull(String value) {
		return value == null || value.isBlank() ? null : value.trim();
	}
}
