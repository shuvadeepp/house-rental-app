package tech.csm.dto;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;

import tech.csm.entity.TenancyEntity;

/**
 * A tenancy with its move-out notice, advance position and room inspection. Money is in rupees.
 * {@code advance.left} = advance - used from advance for the notice-period rent - already refunded.
 * {@code outstanding} is what the tenant still owes on issued bills. The tenant's own view leaves out the
 * owner's inspection notes and the name of who inspected.
 */
public record TenancyResponse(Integer id, Unit unit, Tenant tenant, String applicationNo, String status,
		String statusName, LocalDate startDate, LocalDate endDate, BigDecimal monthlyRent,
		BigDecimal maintenanceCharge, Integer billingDay, Integer dueDay, Notice notice, Advance advance,
		Inspection inspection, BigDecimal outstanding, Integer unpaidBills, String endedReason,
		LocalDateTime createdAt) {

	public record Unit(Integer id, String code, String name) {
	}

	public record Tenant(Integer id, String name, String phone) {
	}

	/** {@code given} is false while the tenancy is ACTIVE. {@code daysLeft} counts down to the move-out date. */
	public record Notice(boolean given, LocalDate noticeDate, LocalDate moveOutDate, Integer daysLeft,
			String changedBy, String changeReason) {
	}

	public record Advance(BigDecimal amount, Integer months, LocalDate paidOn, BigDecimal used, BigDecimal refunded,
			BigDecimal left) {
	}

	/** {@code done} is false until the owner records the check. {@code damageFound} is null until then. */
	public record Inspection(boolean done, LocalDate inspectedOn, String inspectedBy, Boolean damageFound,
			String notes) {
	}

	public static TenancyResponse from(TenancyEntity t, boolean forTenant) {
		boolean noticeGiven = t.noticeDate() != null;
		return new TenancyResponse(t.id(), new Unit(t.unitId(), t.unitCode(), t.unitName()),
				new Tenant(t.userId(), t.tenantName(), t.tenantPhone()), t.applicationNo(), t.statusCode(),
				t.statusName(), t.startDate(), t.endDate(), t.monthlyRent(), t.maintenanceCharge(), t.billingDay(),
				t.dueDay(),
				new Notice(noticeGiven, t.noticeDate(), t.moveOutDate(), t.daysLeft(), t.moveOutChangedByName(),
						t.moveOutChangeReason()),
				new Advance(t.advanceAmount(), t.advanceMonths(), t.advancePaidOn(), t.advanceUsed(),
						t.depositRefunded(), t.advanceLeft()),
				new Inspection(t.inspectedOn() != null, t.inspectedOn(), forTenant ? null : t.inspectedByName(),
						t.damageFound(), forTenant ? null : t.inspectionNotes()),
				t.outstanding(), t.unpaidBills(), t.endedReason(), t.createdAt());
	}
}
