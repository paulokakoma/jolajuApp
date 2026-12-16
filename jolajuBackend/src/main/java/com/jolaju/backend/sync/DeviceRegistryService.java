package com.jolaju.backend.sync;

import java.time.Instant;
import java.util.List;
import java.util.UUID;

import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.security.AuthenticatedUser;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

/**
 * Vincula dispositivos a utilizadores na primeira sincronização.
 *
 * Entregadores têm um único dispositivo ativo. Gestão pode usar vários
 * dispositivos, mas cada pedido continua a exigir um deviceId válido.
 */
@Service
public class DeviceRegistryService {

	private final UserDeviceRepository deviceRepository;

	public DeviceRegistryService(UserDeviceRepository deviceRepository) {
		this.deviceRepository = deviceRepository;
	}

	@Transactional
	public UserDevice ensureBound(String deviceId, String platform, String appVersion, AuthenticatedUser actor) {
		if (!StringUtils.hasText(deviceId)) {
			throw ApiException.badRequest("DEVICE_REQUIRED", "Indique o dispositivo em X-Device-Id.");
		}
		String normalized = deviceId.trim();
		Instant now = Instant.now();

		return deviceRepository.findByDeviceId(normalized)
				.map(device -> {
					if (!device.isActive()) {
						throw ApiException.forbidden("DEVICE_REVOKED", "O dispositivo foi revogado.");
					}
					if (!device.getUserId().equals(actor.id())) {
						// Na gestão o mesmo aparelho é partilhado (gestor e operador):
						// passa para quem entrou. Só o entregador fica preso ao seu.
						if (isCourierOnly(actor)) {
							throw ApiException.forbidden("DEVICE_NOT_BOUND",
									"O dispositivo está vinculado a outro utilizador.");
						}
						device.rebind(actor.id(), now);
					}
					device.touch(appVersion, now);
					return deviceRepository.save(device);
				})
				.orElseGet(() -> register(normalized, platform, appVersion, actor, now));
	}

	private UserDevice register(String deviceId, String platform, String appVersion, AuthenticatedUser actor,
			Instant now) {
		if (isCourierOnly(actor)) {
			List<UserDevice> active = deviceRepository.findByUserIdAndActiveTrue(actor.id());
			if (!active.isEmpty()) {
				throw ApiException.forbidden("DEVICE_NOT_BOUND",
						"Este entregador já tem um dispositivo ativo. Peça ao gestor para desativar o anterior.");
			}
		}
		return deviceRepository.save(new UserDevice(UUID.randomUUID(), actor.id(), deviceId, platform, appVersion,
				now));
	}

	private boolean isCourierOnly(AuthenticatedUser actor) {
		return actor.hasRole("COURIER") && !actor.hasAnyRole("ADMIN", "MANAGER", "FINANCE", "WAREHOUSE");
	}
}
