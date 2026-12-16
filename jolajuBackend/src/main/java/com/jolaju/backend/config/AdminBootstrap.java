package com.jolaju.backend.config;

import java.util.Arrays;
import java.util.HashSet;
import java.util.Set;

import com.jolaju.backend.sequence.CodeSequenceService;
import com.jolaju.backend.user.Role;
import com.jolaju.backend.user.RoleCode;
import com.jolaju.backend.user.RoleRepository;
import com.jolaju.backend.user.User;
import com.jolaju.backend.user.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

@Component
public class AdminBootstrap implements ApplicationRunner {

	private static final Logger log = LoggerFactory.getLogger(AdminBootstrap.class);

	private final RoleRepository roleRepository;
	private final UserRepository userRepository;
	private final PasswordEncoder passwordEncoder;
	private final CodeSequenceService codeSequenceService;
	private final JolajuProperties properties;

	public AdminBootstrap(RoleRepository roleRepository, UserRepository userRepository,
			PasswordEncoder passwordEncoder, CodeSequenceService codeSequenceService,
			JolajuProperties properties) {
		this.roleRepository = roleRepository;
		this.userRepository = userRepository;
		this.passwordEncoder = passwordEncoder;
		this.codeSequenceService = codeSequenceService;
		this.properties = properties;
	}

	@Override
	@Transactional
	public void run(ApplicationArguments args) {
		ensureRoles();
		ensureSequences();
		ensureAdmin();
	}

	private void ensureSequences() {
		codeSequenceService.ensure(CodeSequenceService.CLIENT, 1);
		codeSequenceService.ensure(CodeSequenceService.BOTTLE, 1);
		codeSequenceService.ensure(CodeSequenceService.BOTTLE_TMP, 1);
		codeSequenceService.ensure(CodeSequenceService.ORDER, 1);
		codeSequenceService.ensure(CodeSequenceService.DELIVERY, 1);
	}

	private void ensureRoles() {
		Arrays.stream(RoleCode.values()).forEach(code -> {
			if (roleRepository.findByCode(code).isEmpty()) {
				roleRepository.save(new Role(java.util.UUID.randomUUID(), code, code.displayName()));
			}
		});
	}

	private void ensureAdmin() {
		JolajuProperties.BootstrapAdmin bootstrap = properties.getBootstrapAdmin();
		String username = bootstrap.getUsername().trim().toLowerCase();

		Role adminRole = roleRepository.findByCode(RoleCode.ADMIN)
				.orElseThrow(() -> new IllegalStateException("Perfil ADMIN não encontrado."));

		// Depois da configuração inicial o gestor pode ter outro nome: havendo
		// já um administrador, não se cria outro com a senha inicial.
		if (!userRepository.findByRole(RoleCode.ADMIN).isEmpty()
				&& userRepository.findByUsernameIgnoreCase(username).isEmpty()) {
			return;
		}
		userRepository.findByUsernameIgnoreCase(username).ifPresentOrElse(existing -> {
			if (!existing.roleCodes().contains(RoleCode.ADMIN.name())) {
				Set<Role> roles = new HashSet<>(existing.getRoles());
				roles.add(adminRole);
				existing.getRoles().clear();
				existing.getRoles().addAll(roles);
				userRepository.save(existing);
				log.info("Perfil ADMIN associado ao utilizador existente '{}'.", username);
			}
		}, () -> {
			User admin = User.create(
					username,
					null,
					passwordEncoder.encode(bootstrap.getPassword()),
					bootstrap.getFullName(),
					Set.of(adminRole));
			userRepository.save(admin);
			log.info("Utilizador administrador '{}' criado.", username);
			if ("admin123".equals(bootstrap.getPassword())) {
				log.warn("O administrador está com a palavra-passe inicial. Altere JOLAJU_ADMIN_PASSWORD.");
			}
		});
	}

}
