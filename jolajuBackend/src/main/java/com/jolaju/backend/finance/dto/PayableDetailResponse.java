package com.jolaju.backend.finance.dto;

import java.util.List;

public record PayableDetailResponse(PayableResponse payable, List<PayableOccurrenceResponse> occurrences) {}
