package tech.csm.dto;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;

import tech.csm.entity.DashboardRows.MoveOut;
import tech.csm.entity.DashboardRows.OverdueBill;
import tech.csm.entity.DashboardRows.RecentApplication;
import tech.csm.entity.DashboardRows.TrendMonth;

/**
 * The owner dashboard in one call. Money fields are in rupees.
 * {@code rent.collected} is money really received in the month; {@code rent.fromAdvance} is rent taken from
 * the tenants' advance during their notice period. {@code rent.overdueAmount} counts every month.
 */
public record DashboardResponse(LocalDate month, Units units, Tenancies tenancies, Rent rent,
		Applications applications, Damage damage, Messages messages, List<OverdueBill> overdueBills,
		List<RecentApplication> recentApplications, List<MoveOut> upcomingMoveOuts, List<TrendMonth> monthlyTrend) {

	public record Units(int total, int occupied, int available, int notForRent, int listed) {
	}

	public record Tenancies(int live, int noticesGiven, int moveOutsNext30Days, int activeTenants,
			BigDecimal monthlyRentRoll) {
	}

	public record Rent(int billsThisMonth, BigDecimal billed, BigDecimal dueThisMonth, BigDecimal collected,
			BigDecimal fromAdvance, BigDecimal overdueAmount, int overdueBills, int paidBills, int unpaidBills) {
	}

	public record Applications(int pending, int visitScheduled, int readyToDecide, int refundsDue) {
	}

	public record Damage(int open, int awaitingDecision) {
	}

	public record Messages(int queued, int failed) {
	}
}
