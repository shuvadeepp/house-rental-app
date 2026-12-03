package tech.csm.entity;

import java.time.LocalDateTime;

/**
 * One version of a tenancy's agreement. In a list {@code body}, {@code pdfPath} and the unit/tenant fields are
 * null; {@code bodyLength} is always given.
 */
public record AgreementVersionEntity(Integer id, Integer tenancyId, Integer versionNo, String note, boolean current,
		LocalDateTime acceptedAt, String acceptedIp, Integer changedBy, String changedByName, boolean hasPdf,
		String pdfPath, String body, Integer bodyLength, LocalDateTime createdAt, Integer unitId, String unitCode,
		String unitName, Integer userId, String tenantName) {
}
