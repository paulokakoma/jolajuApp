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
		ensureDefaultCourier();
		ensureDefaultOperator();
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

	/**
	 * Cria o entregador que recebe as entregas por atribuir. Só cria quando
	 * não existe nenhum entregador: a gestão pode mudar o nome e a palavra-passe
	 * desta conta e o arranque não deve repor os valores iniciais.
	 */
	private void ensureDefaultCourier() {
		if (!userRepository.findByRole(RoleCode.COURIER).isEmpty()) {
			return;
		}
		JolajuProperties.BootstrapCourier bootstrap = properties.getBootstrapCourier();
		String username = bootstrap.getUsername().trim().toLowerCase();
		if (userRepository.findByUsernameIgnoreCase(username).isPresent()) {
			log.warn("O nome '{}' já está em uso; não foi criado o entregador padrão.", username);
			return;
		}
		Role courierRole = roleRepository.findByCode(RoleCode.COURIER)
				.orElseThrow(() -> new IllegalStateException("Perfil COURIER não encontrado."));
		User courier = User.create(
				username,
				null,
				passwordEncoder.encode(bootstrap.getPassword()),
				bootstrap.getFullName(),
				Set.of(courierRole));
		userRepository.save(courier);
		log.info("Utilizador entregador padrão '{}' criado.", username);
		if ("entregador123".equals(bootstrap.getPassword())) {
			log.warn("O entregador está com a palavra-passe inicial. Altere-a na gestão ou JOLAJU_COURIER_PASSWORD.");
		}
	}

	/**
	 * Cria o operador que faz o cadastro porta-a-porta. Só cria quando não
	 * existe nenhum operador: a gestão pode mudar o nome e a palavra-passe
	 * desta conta e o arranque não deve repor os valores iniciais.
	 */
	private void ensureDefaultOperator() {
		if (!userRepository.findByRole(RoleCode.OPERATOR).isEmpty()) {
			return;
		}
		JolajuProperties.BootstrapOperator bootstrap = properties.getBootstrapOperator();
		String username = bootstrap.getUsername().trim().toLowerCase();
		if (userRepository.findByUsernameIgnoreCase(username).isPresent()) {
			log.warn("O nome '{}' já está em uso; não foi criado o operador padrão.", username);
			return;
		}
		Role operatorRole = roleRepository.findByCode(RoleCode.OPERATOR)
				.orElseThrow(() -> new IllegalStateException("Perfil OPERATOR não encontrado."));
		User operator = User.create(
				username,
				null,
				passwordEncoder.encode(bootstrap.getPassword()),
				bootstrap.getFullName(),
				Set.of(operatorRole));
		userRepository.save(operator);
		log.info("Utilizador operador padrão '{}' criado.", username);
		if ("lando123".equals(bootstrap.getPassword())) {
			log.warn("O operador está com a palavra-passe inicial. Altere-a na gestão ou JOLAJU_OPERATOR_PASSWORD.");
		}
	}

}
