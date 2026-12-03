package tech.csm.dto;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.List;
import java.util.Locale;

import com.fasterxml.jackson.annotation.JsonInclude;

import tech.csm.entity.BillEntity;

/**
 * A bill. {@code status} is ISSUED, PARTIALLY_PAID, PAID, OVERDUE, PAID_FROM_ADVANCE or CANCELLED
 * (OVERDUE as soon as the due date has passed and something is still unpaid). There is no late fee,
 * so {@code lateFee} is always 0. {@code items} and {@code payments} are only filled on the detail
 * endpoint. {@code monthLabel} reads "December 2026" for a monthly bill, or the date for a one-off bill.
 */
public record BillResponse(Integer id, String billNo, Integer tenancyId, Integer unitId, String unitCode,
		String unitName, Integer tenantUserId, String tenantName, String tenantPhone, LocalDate periodMonth,
		String monthLabel, LocalDate issueDate, LocalDate dueDate, BigDecimal subtotal, BigDecimal lateFee,
		BigDecimal total, BigDecimal paid, BigDecimal outstanding, BigDecimal rent, BigDecimal maintenance,
		BigDecimal extras, String status, String statusName, Integer daysOverdue, LocalDateTime lastPaidAt,
		String lastMethod, String notes, LocalDateTime createdAt,
		@JsonInclude(JsonInclude.Include.NON_NULL) List<BillItemResponse> items,
		@JsonInclude(JsonInclude.Include.NON_NULL) List<PaymentResponse> payments) {

	private static final DateTimeFormatter MONTH = DateTimeFormatter.ofPattern("MMMM yyyy", Locale.ENGLISH);
	private static final DateTimeFormatter DAY = DateTimeFormatter.ofPattern("dd MMM yyyy", Locale.ENGLISH);

	public static BillResponse from(BillEntity b, List<BillItemResponse> items, List<PaymentResponse> payments) {
		String label = b.periodMonth() == null ? null
				: (b.periodMonth().getDayOfMonth() == 1 ? b.periodMonth().format(MONTH) : b.periodMonth().format(DAY));
		return new BillResponse(b.id(), b.billNo(), b.tenancyId(), b.unitId(), b.unitCode(), b.unitName(),
				b.userId(), b.tenantName(), b.tenantPhone(), b.periodMonth(), label, b.issueDate(), b.dueDate(),
				b.subtotal(), b.lateFee(), b.total(), b.paid(), b.outstanding(), b.rentAmount(),
				b.maintenanceAmount(), b.extrasAmount(), b.statusCode(), b.statusName(), b.daysOverdue(),
				b.lastPaidAt(), b.lastMethod(), b.notes(), b.createdAt(), items, payments);
	}
}
