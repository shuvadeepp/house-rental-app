package tech.csm.dto;

import java.math.BigDecimal;
import java.time.LocalDateTime;

import tech.csm.entity.PaymentEntity;

/**
 * One payment or refund. {@code status} is PENDING (an online payment that has not finished),
 * SUCCESS, FAILED or REFUNDED. A payment with method ADVANCE_ADJUST is rent taken from the advance.
 */
public record PaymentResponse(Integer id, Integer billId, String billNo, String applicationNo, String unitCode,
		String tenantName, String purpose, String purposeName, String method, String methodName, BigDecimal amount,
		LocalDateTime paidAt, String gateway, String referenceNo, String status, String statusName,
		String recordedByName, LocalDateTime createdAt) {

	public static PaymentResponse from(PaymentEntity p) {
		return new PaymentResponse(p.id(), p.billId(), p.billNo(), p.applicationNo(), p.unitCode(),
				p.tenantName(), p.purposeCode(), p.purposeName(), p.methodCode(), p.methodName(), p.amount(),
				p.paidAt(), p.gateway(), p.referenceNo(), p.statusCode(), p.statusName(), p.recordedByName(),
				p.createdAt());
	}
}
