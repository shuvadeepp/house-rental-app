package tech.csm.dto;

import java.math.BigDecimal;
import java.time.LocalDate;

/**
 * Returned to the applicant right after submitting. The advance terms shown here are the ones
 * LOCKED on the application. {@code paymentMode} is MOCK (test gateway, pay through
 * /advance/mock-pay) or RAZORPAY (pay through the gateway). The owner can also record a cash/UPI
 * payment instead.
 */
public record ApplicationSubmittedResponse(String applicationNo, String status, String statusName, Integer unitId,
		String unitCode, String unitName, LocalDate preferredMoveIn, Integer advanceMonths, BigDecimal advanceAmount,
		String advanceStatus, String paymentMode, String nextStep) {
}
