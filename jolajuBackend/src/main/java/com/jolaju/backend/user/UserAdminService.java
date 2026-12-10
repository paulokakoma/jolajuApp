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
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Gestão de utilizadores (entregadores, gestores, financeiro, armazém).
 * Cada alteração é auditada e publicada no change feed como {@code USER}.
 */
@Service
public class UserAdminService {

	private final UserRepository userRepository;
	private final RoleRepository roleRepository;
	private final PasswordEncoder passwordEncoder;
	private final EventRecorder eventRecorder;
	private final SyncChangeRecorder changeRecorder;

	public UserAdminService(UserRepository userRepository, RoleRepository roleRepository,
			PasswordEncoder passwordEncoder, EventRecorder eventRecorder, SyncChangeRecorder changeRecorder) {
		this.userRepository = userRepository;
		this.roleRepository = roleRepository;
		this.passwordEncoder = passwordEncoder;
		this.eventRecorder = eventRecorder;
		this.changeRecorder = changeRecorder;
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
		String username = request.username().trim().toLowerCase(Locale.ROOT);
		if (userRepository.findByUsernameIgnoreCase(username).isPresent()) {
			throw ApiException.conflict("USERNAME_TAKEN", "Já existe um utilizador com este nome de acesso.");
		}
		Set<Role> roles = roles(request.roles());
		requireAdminForAdminRole(roles, actor);
		User user = User.create(username, blankToNull(request.email()),
				passwordEncoder.encode(request.password()), request.fullName().trim(), roles);
		userRepository.save(user);
		publish("USER_CREATED", "CREATED", user, actor, deviceId,
				Map.of("username", username, "roles", user.roleCodes()));
		return UserView.from(user);
	}

	@Transactional
	public UserView update(UUID id, UpdateUserRequest request, AuthenticatedUser actor, String deviceId) {
		User user = find(id);
		if (request.fullName() != null) {
			user.rename(request.fullName().trim());
		}
		if (request.email() != null) {
			user.changeEmail(blankToNull(request.email()));
		}
		if (request.roles() != null) {
			Set<Role> roles = roles(request.roles());
			requireAdminForAdminRole(roles, actor);
			if (actor != null && actor.id().equals(id) && roles.stream().noneMatch(r -> r.getCode() == RoleCode.ADMIN)
					&& user.roleCodes().contains(RoleCode.ADMIN.name())) {
				throw ApiException.badRequest("CANNOT_DEMOTE_SELF", "Não pode retirar o seu próprio perfil de administrador.");
			}
			user.replaceRoles(roles);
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
		User user = find(id);
		user.changePassword(passwordEncoder.encode(password));
		userRepository.save(user);
		eventRecorder.record("USER_PASSWORD_RESET", "USER", id, actor, deviceId, Map.of("userId", id));
	}

	private void publish(String eventType, String operation, User user, AuthenticatedUser actor,
			String deviceId, Map<String, Object> payload) {
		eventRecorder.record(eventType, "USER", user.getId(), actor, deviceId, new java.util.LinkedHashMap<>(payload));
		changeRecorder.record("USER", user.getId(), operation, UserView.from(user),
				actor == null ? null : actor.id(), deviceId);
	}

	private void requireAdminForAdminRole(Set<Role> roles, AuthenticatedUser actor) {
		boolean grantsAdmin = roles.stream().anyMatch(r -> r.getCode() == RoleCode.ADMIN);
		if (grantsAdmin && (actor == null || !actor.hasRole("ADMIN"))) {
			throw ApiException.forbidden("ADMIN_REQUIRED", "Só um administrador pode atribuir o perfil de administrador.");
		}
	}

	private Set<Role> roles(Set<String> codes) {
		Set<Role> roles = new HashSet<>();
		for (String code : codes) {
			RoleCode roleCode = roleCode(code);
			roles.add(roleRepository.findByCode(roleCode)
					.orElseThrow(() -> ApiException.badRequest("INVALID_ROLE", "Perfil inexistente: " + code)));
		}
		if (roles.isEmpty()) {
			throw ApiException.badRequest("ROLE_REQUIRED", "Indique pelo menos um perfil.");
		}
		return roles;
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
