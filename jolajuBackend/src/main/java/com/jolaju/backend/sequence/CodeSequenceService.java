package com.jolaju.backend.sequence;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class CodeSequenceService {

	public static final String CLIENT = "client";
	public static final String BOTTLE = "bottle";
	public static final String BOTTLE_TMP = "bottle_tmp";
	public static final String ORDER = "order";
	public static final String DELIVERY = "delivery";

	private final CodeSequenceRepository repository;
	private final com.jolaju.backend.bottle.BottleRepository bottles;

	public CodeSequenceService(CodeSequenceRepository repository,
			com.jolaju.backend.bottle.BottleRepository bottles) {
		this.repository = repository;
		this.bottles = bottles;
	}

	@Transactional
	public String nextClientCode() {
		return nextCode(CLIENT, "CLI-%06d");
	}

	@Transactional
	public String nextBottleCode() {
		// O bloqueio da sequência serializa as entradas; o número segue o maior
		// em uso, para os códigos não ficarem com buracos (1, 3, 6, 140...).
		repository.findForUpdate(BOTTLE)
				.orElseThrow(() -> new IllegalStateException("Sequência não inicializada: " + BOTTLE));
		long max = 0;
		for (String code : bottles.findAliveGarCodes()) {
			try {
				max = Math.max(max, Long.parseLong(code.substring(4)));
			}
			catch (NumberFormatException ignored) {
				// Código escrito à mão fora do formato: não conta.
			}
		}
		return "GAR-%06d".formatted(max + 1);
	}

	@Transactional
	public String nextProvisionalBottleCode() {
		return nextCode(BOTTLE_TMP, "TMP-%06d");
	}

	@Transactional
	public String nextOrderCode() {
		return nextCode(ORDER, "ENC-%06d");
	}

	@Transactional
	public String nextDeliveryCode() {
		return nextCode(DELIVERY, "ENT-%06d");
	}

	@Transactional
	public String nextCode(String name, String format) {
		CodeSequence sequence = repository.findForUpdate(name)
				.orElseThrow(() -> new IllegalStateException("Sequência não inicializada: " + name));
		return format.formatted(sequence.takeNext());
	}

	@Transactional
	public void ensure(String name, long initialValue) {
		if (repository.findById(name).isEmpty()) {
			repository.save(new CodeSequence(name, initialValue));
		}
	}

}
