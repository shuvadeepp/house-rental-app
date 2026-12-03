package tech.csm.entity;

import java.math.BigDecimal;
import java.time.LocalDate;

/** Dashboard numbers for one month. */
public record BillSummaryEntity(LocalDate month, long bills, BigDecimal billed, BigDecimal dueThisMonth,
		BigDecimal collected, BigDecimal fromAdvance, BigDecimal overdueAmount, long overdueBills, long paidBills,
		long unpaidBills) {
}
