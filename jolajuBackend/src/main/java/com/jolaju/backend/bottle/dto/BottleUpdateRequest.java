package com.jolaju.backend.bottle.dto;

import java.util.UUID;

import com.jolaju.backend.bottle.BottleCondition;

import jakarta.validation.constraints.Size;

/** Campos em falta ficam como estão. */
public record BottleUpdateRequest(@Size(max = 40) String code, UUID bottleTypeId, BottleCondition condition) {
}
