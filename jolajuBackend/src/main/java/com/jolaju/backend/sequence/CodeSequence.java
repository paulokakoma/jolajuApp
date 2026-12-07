package com.jolaju.backend.sequence;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

@Entity
@Table(name = "code_sequences")
public class CodeSequence {

	@Id
	@Column(length = 60)
	private String name;

	@Column(name = "next_value", nullable = false)
	private long nextValue;

	protected CodeSequence() {
	}

	public CodeSequence(String name, long nextValue) {
		this.name = name;
		this.nextValue = nextValue;
	}

	public String getName() {
		return name;
	}

	public long getNextValue() {
		return nextValue;
	}

	public long takeNext() {
		long value = nextValue;
		nextValue = value + 1;
		return value;
	}

}
