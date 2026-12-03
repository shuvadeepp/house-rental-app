package tech.csm.entity;

import java.math.BigDecimal;
import java.time.LocalDateTime;

/** What an applicant may see about their own application (looked up by application no + phone). */
public record PublicApplicationStatusEntity(Integer id, String applicationNo, String applicantName, Integer unitId,
		String unitCode, String unitName, Integer statusId, String statusCode, String statusName,
		Integer advanceMonths, BigDecimal advanceAmount, String advanceStatus, LocalDateTime visitAt,
		String rejectionReason, LocalDateTime createdAt) {
}
