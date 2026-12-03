package tech.csm.entity;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;

/** A t_application row with its unit, status, derived advance status and counters (owner/admin view). */
public record ApplicationEntity(Integer id, String applicationNo, Integer unitId, String unitCode, String unitName,
		String applicantName, String phone, String email, String occupation, String employer, Integer familyMembers,
		boolean hasPets, LocalDate preferredMoveIn, Integer expectedStayMonths, String message,
		Integer advanceMonths, BigDecimal advanceAmount, BigDecimal monthlyRent, BigDecimal maintenanceCharge,
		Integer statusId, String statusCode, String statusName, LocalDateTime visitAt, String ownerNote,
		String rejectionReason, Integer userId, Integer reviewedBy, String reviewedByName,
		LocalDateTime reviewedAt, String advanceStatus, Integer occupantCount, Integer photoDocumentId,
		Integer tenancyId, LocalDateTime createdAt, LocalDateTime updatedAt) {
}
