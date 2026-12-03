package tech.csm.entity;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;

/** One row of USP_TENANCY_GET_ALL / USP_TENANCY_GET_BY_ID (both return the same columns). */
public record TenancyEntity(Integer id, Integer unitId, String unitCode, String unitName, Integer userId,
		String tenantName, String tenantPhone, Integer applicationId, String applicationNo, LocalDate startDate,
		LocalDate endDate, BigDecimal monthlyRent, BigDecimal maintenanceCharge, BigDecimal advanceAmount,
		Integer advanceMonths, LocalDate advancePaidOn, Integer billingDay, Integer dueDay, LocalDate noticeDate,
		LocalDate moveOutDate, Integer daysLeft, Integer moveOutChangedBy, String moveOutChangedByName,
		String moveOutChangeReason, String endedReason, LocalDate inspectedOn, Integer inspectedBy,
		String inspectedByName, Boolean damageFound, String inspectionNotes, Integer statusId, String statusCode,
		String statusName, BigDecimal advanceUsed, BigDecimal depositRefunded, BigDecimal advanceLeft,
		BigDecimal outstanding, Integer unpaidBills, LocalDateTime createdAt) {
}
