package tech.csm.entity;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;

/**
 * A t_bill row with its tenancy, unit, tenant, amounts split by kind, and the EFFECTIVE status
 * (an unpaid bill past its due date reads OVERDUE even before the nightly job has run).
 */
public record BillEntity(Integer id, String billNo, Integer tenancyId, Integer unitId, String unitCode,
		String unitName, Integer userId, String tenantName, String tenantPhone, LocalDate periodMonth,
		LocalDate issueDate, LocalDate dueDate, BigDecimal subtotal, BigDecimal lateFee, BigDecimal total,
		BigDecimal paid, BigDecimal outstanding, BigDecimal rentAmount, BigDecimal maintenanceAmount,
		Integer storedStatusId, String statusCode, String statusName, Integer daysOverdue,
		LocalDateTime lastPaidAt, String lastMethod, String notes, LocalDateTime createdAt,
		BigDecimal extrasAmount) {
}
