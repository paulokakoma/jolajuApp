package com.jolaju.backend.delivery.dto;
import java.util.UUID;
import jakarta.validation.constraints.NotNull;
public record AssignCourierRequest(@NotNull UUID courierId) {}
