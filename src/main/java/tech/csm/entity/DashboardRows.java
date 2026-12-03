package tech.csm.entity;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;

/** Rows returned by the read-only dashboard procedures. */
public final class DashboardRows {

	private DashboardRows() {
	}

	/** Every number of the owner dashboard, flat as the procedure returns it. */
	public record Summary(LocalDate month, int unitsTotal, int unitsOccupied, int unitsAvailable,
			int unitsNotForRent, int unitsListed, int tenanciesLive, int noticesGiven, int moveOutsNext30Days,
			int activeTenants, BigDecimal monthlyRentRoll, int billsThisMonth, BigDecimal billedThisMonth,
			BigDecimal rentDueThisMonth, BigDecimal collectedThisMonth, BigDecimal fromAdvanceThisMonth,
			BigDecimal overdueAmount, int overdueBills, int paidBillsThisMonth, int unpaidBillsThisMonth,
			int applicationsPending, int applicationsVisitScheduled, int applicationsReadyToDecide, int refundsDue,
			int damageOpen, int damageAwaitingDecision, int notificationsQueued, int notificationsFailed) {
	}

	public record OverdueBill(Integer billId, String billNo, Integer tenancyId, String unitCode, String tenantName,
			String tenantPhone, LocalDate periodMonth, LocalDate dueDate, BigDecimal outstanding, int daysOverdue) {
	}

	public record RecentApplication(Integer applicationId, String applicationNo, String applicantName, String phone,
			String unitCode, String unitName, String statusCode, String statusName, BigDecimal advanceAmount,
			boolean advancePaid, LocalDateTime visitAt, LocalDateTime createdAt) {
	}

	public record MoveOut(Integer tenancyId, String unitCode, String unitName, String tenantName, String tenantPhone,
			LocalDate noticeDate, LocalDate moveOutDate, int daysLeft) {
	}

	public record TrendMonth(LocalDate month, BigDecimal billed, BigDecimal collected, BigDecimal fromAdvance) {
	}

	/** A tenant's own overview. The tenancy fields are null when they have no live tenancy. */
	public record TenantOverview(Integer userId, String tenantName, Integer tenancyId, Integer unitId,
			String unitCode, String unitName, String tenancyStatus, BigDecimal monthlyRent,
			BigDecimal maintenanceCharge, BigDecimal advanceAmount, Integer advanceMonths, LocalDate startDate,
			LocalDate endDate, LocalDate noticeDate, LocalDate moveOutDate, BigDecimal outstanding, int overdueBills,
			Integer nextBillId, LocalDate nextDueDate, BigDecimal nextDueAmount, int unreadNotifications) {
	}
}
