package tech.csm.dto;

import java.math.BigDecimal;
import java.time.LocalDate;

import tech.csm.entity.BillSummaryEntity;

/**
 * Numbers for the owner dashboard. {@code collected} is money received in that calendar month (cash,
 * UPI, online) and does NOT include rent taken from the advance, which is {@code fromAdvance}.
 * {@code overdueAmount} counts every month, not only the chosen one.
 */
public record BillSummaryResponse(LocalDate month, long bills, BigDecimal billed, BigDecimal dueThisMonth,
		BigDecimal collected, BigDecimal fromAdvance, BigDecimal overdueAmount, long overdueBills, long paidBills,
		long unpaidBills) {

	public static BillSummaryResponse from(BillSummaryEntity s) {
		return new BillSummaryResponse(s.month(), s.bills(), s.billed(), s.dueThisMonth(), s.collected(),
				s.fromAdvance(), s.overdueAmount(), s.overdueBills(), s.paidBills(), s.unpaidBills());
	}
}
