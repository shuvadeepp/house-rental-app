package tech.csm.entity;

import java.math.BigDecimal;
import java.time.LocalDateTime;

/**
 * A t_payment row with readable purpose, method and status, plus the bill / application / unit /
 * tenant it belongs to. Every payment procedure returns this same set of columns.
 */
public record PaymentEntity(Integer id, Integer billId, String billNo, Integer applicationId,
		String applicationNo, Integer tenancyId, String unitCode, String tenantName, Integer purposeId,
		String purposeCode, String purposeName, Integer methodId, String methodCode, String methodName,
		BigDecimal amount, LocalDateTime paidAt, String gateway, String gatewayPaymentId, String referenceNo,
		Integer statusId, String statusCode, String statusName, Integer recordedBy, String recordedByName,
		LocalDateTime createdAt) {
}
