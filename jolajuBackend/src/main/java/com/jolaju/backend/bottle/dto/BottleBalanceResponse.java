package com.jolaju.backend.bottle.dto;

import java.util.UUID;

import com.jolaju.backend.bottle.BottleState;
import com.jolaju.backend.bottle.HolderType;

public record BottleBalanceResponse(BottleState physicalState, HolderType holderType, UUID holderId,
		UUID bottleTypeId, String bottleTypeName, long quantity) {
}
