package com.jolaju.backend.bottle.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record ReverseMovementRequest(@NotBlank @Size(max = 300) String reason) {
}
