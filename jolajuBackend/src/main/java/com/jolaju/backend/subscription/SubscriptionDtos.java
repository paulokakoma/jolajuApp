package com.jolaju.backend.subscription;

import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** Pedidos e respostas dos planos, promoções e subscrições. */
public final class SubscriptionDtos {
	private SubscriptionDtos() {}

	public record PlanRequest(@NotBlank @Size(max = 120) String name, @NotNull @Min(1) Integer refillsPerCycle,
			@NotNull @Min(1) Integer intervalDays, @Min(1) Integer bottlesPerRefill,
			@NotNull @DecimalMin("0") BigDecimal price, Boolean active) {}

	public record PlanResponse(UUID id, String name, int refillsPerCycle, int intervalDays, int bottlesPerRefill,
			BigDecimal price, boolean active) {
		static PlanResponse from(Plan p) {
			return new PlanResponse(p.getId(), p.getName(), p.getRefillsPerCycle(), p.getIntervalDays(),
					p.getBottlesPerRefill(), p.getPrice(), p.isActive());
		}
	}

	public record PromotionRequest(@NotBlank @Size(max = 120) String name,
			@DecimalMin("0") @DecimalMax("100") BigDecimal discountPercent, @Min(0) Integer freeRefills,
			LocalDate startsOn, LocalDate endsOn, Boolean active) {}

	public record PromotionResponse(UUID id, String name, BigDecimal discountPercent, int freeRefills,
			LocalDate startsOn, LocalDate endsOn, boolean active) {
		static PromotionResponse from(Promotion p) {
			return new PromotionResponse(p.getId(), p.getName(), p.getDiscountPercent(), p.getFreeRefills(),
					p.getStartsOn(), p.getEndsOn(), p.isActive());
		}
	}

	public record SubscribeRequest(@NotNull UUID clientId, @NotNull UUID planId, UUID promotionId,
			LocalDate startsOn) {}

	public record EndRequest(@NotBlank @Size(max = 300) String reason) {}

	public record ExtraRequest(@NotNull LocalDate date, @Min(1) Integer bottles) {}

	public record SubscriptionResponse(UUID id, UUID clientId, UUID planId, String planName, UUID promotionId,
			String promotionName, SubscriptionStatus status, LocalDate startsOn, int cycleNumber,
			LocalDate cycleStartsOn, LocalDate cycleEndsOn, int refillsPerCycle, int freeRefills, int intervalDays,
			int bottlesPerRefill, BigDecimal planPrice, BigDecimal discountPercent, BigDecimal price,
			int deliveriesInCycle, int doneInCycle, LocalDate nextDelivery, String endReason, Instant endedAt) {}
}
