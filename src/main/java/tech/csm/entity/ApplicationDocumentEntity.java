package tech.csm.entity;

import java.time.LocalDateTime;

/** A t_application_document row (the passport-size photo, later maybe ID proofs). */
public record ApplicationDocumentEntity(Integer id, Integer applicationId, Integer documentTypeId,
		String documentTypeCode, String documentTypeName, String filePath, String originalName, boolean verified,
		LocalDateTime createdAt) {
}
