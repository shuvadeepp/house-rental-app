package tech.csm.dto;

import java.math.BigDecimal;
import java.time.LocalDateTime;

import tech.csm.entity.PublicApplicationStatusEntity;

/** What an applicant sees about their own application. Nothing about other people. */
public record PublicApplicationStatusResponse(String applicationNo, String applicantName, String unitCode,
		String unitName, String status, String statusName, Integer advanceMonths, BigDecimal advanceAmount,
		String advanceStatus, String paymentMode, LocalDateTime visitAt, String rejectionReason,
		LocalDateTime createdAt) {

	public static PublicApplicationStatusResponse from(PublicApplicationStatusEntity s, String paymentMode) {
		return new PublicApplicationStatusResponse(s.applicationNo(), s.applicantName(), s.unitCode(),
				s.unitName(), s.statusCode(), s.statusName(), s.advanceMonths(), s.advanceAmount(),
				s.advanceStatus(), paymentMode, s.visitAt(), s.rejectionReason(), s.createdAt());
	}
}
