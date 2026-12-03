package tech.csm.dto;

import java.math.BigDecimal;

import tech.csm.entity.BillItemEntity;

/** One line of a bill: rent, maintenance, electricity, damage charge, adjustment... */
public record BillItemResponse(Integer id, Integer typeId, String type, String typeName, String description,
		BigDecimal amount) {

	public static BillItemResponse from(BillItemEntity i) {
		return new BillItemResponse(i.id(), i.typeId(), i.typeCode(), i.typeName(), i.description(), i.amount());
	}
}
