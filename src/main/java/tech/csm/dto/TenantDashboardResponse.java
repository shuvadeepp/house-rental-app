package tech.csm.dto;

import java.math.BigDecimal;
import java.time.LocalDate;

import tech.csm.entity.DashboardRows.TenantOverview;

/**
 * A tenant's own overview. {@code hasTenancy} is false (and the tenancy fields are null) when the tenant
 * has no live tenancy. {@code outstanding} and the "next bill" fields cover all of the tenant's unpaid bills.
 */
public record TenantDashboardResponse(boolean hasTenancy, String tenantName, Tenancy tenancy, BigDecimal outstanding,
		int overdueBills, NextBill nextBill, int unreadNotifications) {

	public record Tenancy(Integer id, Integer unitId, String unitCode, String unitName, String status,
			BigDecimal monthlyRent, BigDecimal maintenance, BigDecimal advanceAmount, Integer advanceMonths,
			LocalDate startDate, LocalDate agreementEnds, LocalDate noticeDate, LocalDate moveOutDate) {
	}

	public record NextBill(Integer billId, LocalDate dueDate, BigDecimal amountDue) {
	}

	public static TenantDashboardResponse from(TenantOverview t) {
		Tenancy tenancy = t.tenancyId() == null ? null
				: new Tenancy(t.tenancyId(), t.unitId(), t.unitCode(), t.unitName(), t.tenancyStatus(),
						t.monthlyRent(), t.maintenanceCharge(), t.advanceAmount(), t.advanceMonths(), t.startDate(),
						t.endDate(), t.noticeDate(), t.moveOutDate());
		NextBill next = t.nextBillId() == null ? null : new NextBill(t.nextBillId(), t.nextDueDate(), t.nextDueAmount());
		return new TenantDashboardResponse(tenancy != null, t.tenantName(), tenancy, t.outstanding(), t.overdueBills(),
				next, t.unreadNotifications());
	}
}
