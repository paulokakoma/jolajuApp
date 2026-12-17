package com.jolaju.backend.delivery;

import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.util.List;
import java.util.UUID;

import com.jolaju.backend.config.JolajuProperties;
import com.jolaju.backend.delivery.dto.AssignCourierRequest;
import com.jolaju.backend.user.RoleCode;
import com.jolaju.backend.user.User;
import com.jolaju.backend.user.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;

/**
 * Atribui diariamente as entregas pendentes ao entregador padrão.
 *
 * <p>A seleção é estável mesmo quando a gestão altera o nome de acesso ou a
 * palavra-passe da conta: por omissão usa o primeiro entregador ativo (o
 * criado no arranque), com um override opcional por nome de acesso. As entregas
 * já atribuídas nunca são sobrescritas e as futuras ficam para o seu próprio
 * dia. Toda a atribuição passa por {@link DeliveryService#assignCourier}, pelo
 * que o evento operacional e a alteração em {@code sync_changes} são gravados
 * normalmente — é assim que as apps de gestão e do entregador ficam a par.
 */
@Service
public class DeliveryAssignmentService {

	private static final Logger log = LoggerFactory.getLogger(DeliveryAssignmentService.class);

	private static final String SYSTEM_DEVICE = "sistema";
	private static final ZoneId DEFAULT_ZONE = ZoneId.of("Africa/Luanda");
	private static final List<DeliveryStatus> ASSIGNABLE_STATUSES =
			List.of(DeliveryStatus.PENDENTE, DeliveryStatus.REMARCADA);

	private final DeliveryRepository deliveryRepository;
	private final UserRepository userRepository;
	private final DeliveryService deliveryService;
	private final JolajuProperties properties;

	public DeliveryAssignmentService(DeliveryRepository deliveryRepository, UserRepository userRepository,
			DeliveryService deliveryService, JolajuProperties properties) {
		this.deliveryRepository = deliveryRepository;
		this.userRepository = userRepository;
		this.deliveryService = deliveryService;
		this.properties = properties;
	}

	/** Recupera atribuições em falta depois de o servidor ter estado parado. */
	@EventListener(ApplicationReadyEvent.class)
	public void onStartup() {
		try {
			assignPending();
		} catch (RuntimeException exception) {
			log.error("Falha na atribuição inicial de entregas: {}", exception.getMessage(), exception);
		}
	}

	@Scheduled(cron = "${jolaju.assignment.cron:0 0 7 * * *}",
			zone = "${jolaju.assignment.zone:Africa/Luanda}")
	public void assignPending() {
		UUID courierId = defaultCourierId();
		if (courierId == null) {
			log.warn("Atribuição diária ignorada: não há entregador ativo configurado.");
			return;
		}

		Instant endOfToday = LocalDate.now(zone())
				.plusDays(1)
				.atStartOfDay(zone())
				.toInstant();
		List<Delivery> due = deliveryRepository
				.findByCourierIdIsNullAndStatusInAndScheduledForLessThanOrderByScheduledForAsc(
						ASSIGNABLE_STATUSES, endOfToday);

		int assigned = 0;
		int failed = 0;
		for (Delivery delivery : due) {
			try {
				deliveryService.assignCourier(
						delivery.getId(), new AssignCourierRequest(courierId), null, SYSTEM_DEVICE);
				assigned++;
			} catch (RuntimeException exception) {
				failed++;
				log.warn("Não foi possível atribuir a entrega {} ao entregador padrão: {}",
						delivery.getCode(), exception.getMessage());
			}
		}
		if (assigned > 0 || failed > 0) {
			log.info("Atribuição diária: {} entrega(s) atribuídas, {} falha(s).", assigned, failed);
		}
	}

	private UUID defaultCourierId() {
		String configured = properties.getAssignment().getDefaultCourierUsername();
		if (configured != null && !configured.isBlank()) {
			return userRepository.findByUsernameIgnoreCase(configured.trim())
					.filter(DeliveryAssignmentService::isActiveCourier)
					.map(User::getId)
					.orElse(null);
		}
		return userRepository.findByRole(RoleCode.COURIER).stream()
				.filter(DeliveryAssignmentService::isActiveCourier)
				.findFirst()
				.map(User::getId)
				.orElse(null);
	}

	private static boolean isActiveCourier(User user) {
		return user.isActive() && user.roleCodes().contains(RoleCode.COURIER.name());
	}

	private ZoneId zone() {
		String configured = properties.getAssignment().getZone();
		if (configured == null || configured.isBlank()) {
			return DEFAULT_ZONE;
		}
		try {
			return ZoneId.of(configured);
		} catch (RuntimeException exception) {
			log.warn("Fuso horário '{}' inválido; a usar {}.", configured, DEFAULT_ZONE);
			return DEFAULT_ZONE;
		}
	}
}
