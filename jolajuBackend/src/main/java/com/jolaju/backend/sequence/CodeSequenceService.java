package com.jolaju.backend.sequence;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class CodeSequenceService {

	public static final String CLIENT = "client";

	private final CodeSequenceRepository repository;

	public CodeSequenceService(CodeSequenceRepository repository) {
		this.repository = repository;
	}

	@Transactional
	public String nextClientCode() {
		CodeSequence sequence = repository.findForUpdate(CLIENT)
				.orElseThrow(() -> new IllegalStateException("Sequência de clientes não inicializada."));
		return "CLI-%06d".formatted(sequence.takeNext());
	}

	@Transactional
	public void ensure(String name, long initialValue) {
		if (repository.findById(name).isEmpty()) {
			repository.save(new CodeSequence(name, initialValue));
		}
	}

}
