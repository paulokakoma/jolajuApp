package com.jolaju.backend.sync;

import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;

import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.stereotype.Service;

/**
 * Impede dois pushes concorrentes do mesmo dispositivo.
 *
 * Usa Redis quando disponível e degrada para um lock em memória. A degradação
 * mantém o ambiente de testes e instalações sem Redis funcional.
 */
@Service
public class SyncDeviceLock {

	private static final Duration TTL = Duration.ofSeconds(30);
	private static final String KEY_PREFIX = "jolaju:sync:lock:";
	private static final DefaultRedisScript<Long> RELEASE_SCRIPT = new DefaultRedisScript<>(
			"if redis.call('get', KEYS[1]) == ARGV[1] then return redis.call('del', KEYS[1]) else return 0 end",
			Long.class);

	private final StringRedisTemplate redis;
	private final ConcurrentHashMap<String, LocalLock> localLocks = new ConcurrentHashMap<>();
	private volatile long redisRetryAt;

	public SyncDeviceLock(StringRedisTemplate redis) {
		this.redis = redis;
	}

	public String acquire(String deviceId) {
		String token = UUID.randomUUID().toString();
		if (System.currentTimeMillis() >= redisRetryAt) {
			try {
				Boolean acquired = redis.opsForValue().setIfAbsent(KEY_PREFIX + deviceId, token, TTL);
				if (Boolean.TRUE.equals(acquired)) {
					return "redis:" + token;
				}
				return null;
			}
			catch (RuntimeException exception) {
				// Redis indisponível: usa o fallback local durante 30 segundos.
				redisRetryAt = System.currentTimeMillis() + TTL.toMillis();
			}
		}
		return acquireLocal(deviceId, token) ? "local:" + token : null;
	}

	public void release(String deviceId, String handle) {
		if (handle == null) {
			return;
		}
		String token = handle.substring(handle.indexOf(':') + 1);
		if (handle.startsWith("redis:")) {
			try {
				redis.execute(RELEASE_SCRIPT, List.of(KEY_PREFIX + deviceId), token);
				redisRetryAt = 0L;
			}
			catch (RuntimeException exception) {
				redisRetryAt = System.currentTimeMillis() + TTL.toMillis();
			}
			return;
		}
		localLocks.computeIfPresent(deviceId, (key, lock) -> lock.token.equals(token) ? null : lock);
	}

	private boolean acquireLocal(String deviceId, String token) {
		Instant expiresAt = Instant.now().plus(TTL);
		LocalLock created = new LocalLock(token, expiresAt);
		return localLocks.compute(deviceId, (key, current) -> {
			if (current == null || current.expiresAt.isBefore(Instant.now())) {
				return created;
			}
			return current;
		}).token.equals(token);
	}

	private record LocalLock(String token, Instant expiresAt) {
	}
}
