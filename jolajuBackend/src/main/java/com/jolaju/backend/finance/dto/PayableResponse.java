package com.jolaju.backend.finance.dto;
import java.math.BigDecimal; import java.time.Instant; import java.time.LocalDate; import java.util.UUID;
import com.jolaju.backend.finance.Payable; import com.jolaju.backend.finance.PayableRecurrence; import com.jolaju.backend.finance.PayableType;
public record PayableResponse(UUID id, String name, String payee, UUID categoryId, PayableType payableType,
		BigDecimal estimatedAmount, BigDecimal fixedAmount, int dueDay, Integer alertDay, Integer alertDaysBefore,
		PayableRecurrence recurrence, LocalDate startDate, LocalDate endDate, UUID responsibleId, String notes,
		boolean active, Instant createdAt, Instant updatedAt) {
	public static PayableResponse from(Payable p){ return new PayableResponse(p.getId(), p.getName(), p.getPayee(), p.getCategoryId(), p.getPayableType(), p.getEstimatedAmount(), p.getFixedAmount(), p.getDueDay(), p.getAlertDay(), p.getAlertDaysBefore(), p.getRecurrence(), p.getStartDate(), p.getEndDate(), p.getResponsibleId(), p.getNotes(), p.isActive(), p.getCreatedAt(), p.getUpdatedAt()); }
}
