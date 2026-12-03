package tech.csm.entity;

import java.math.BigDecimal;

/** One line of a bill. */
public record BillItemEntity(Integer id, Integer billId, Integer typeId, String typeCode, String typeName,
		String description, BigDecimal amount, String refType, Integer refId) {
}
