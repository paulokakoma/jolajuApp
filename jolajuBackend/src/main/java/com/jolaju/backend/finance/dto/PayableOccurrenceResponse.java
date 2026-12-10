package com.jolaju.backend.finance.dto;
import java.math.BigDecimal; import java.time.Instant; import java.time.LocalDate; import java.util.UUID;
import com.jolaju.backend.finance.PayableOccurrence; import com.jolaju.backend.finance.PayableOccurrenceStatus;
public record PayableOccurrenceResponse(UUID id, UUID payableId, String period, LocalDate dueDate, LocalDate alertDate,
		BigDecimal expectedAmount, BigDecimal confirmedAmount, BigDecimal paidAmount, PayableOccurrenceStatus status,
		Instant paidAt, String cancelledReason, Instant createdAt, Instant updatedAt) {
	public static PayableOccurrenceResponse from(PayableOccurrence o){ return new PayableOccurrenceResponse(o.getId(), o.getPayableId(), o.getPeriod(), o.getDueDate(), o.getAlertDate(), o.getExpectedAmount(), o.getConfirmedAmount(), o.getPaidAmount(), o.getStatus(), o.getPaidAt(), o.getCancelledReason(), o.getCreatedAt(), o.getUpdatedAt()); }
}
