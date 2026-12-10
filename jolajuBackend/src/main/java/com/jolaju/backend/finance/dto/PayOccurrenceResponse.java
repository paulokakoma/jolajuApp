package com.jolaju.backend.finance.dto;

public record PayOccurrenceResponse(PayableOccurrenceResponse occurrence, FinanceMovementResponse movement) {}
