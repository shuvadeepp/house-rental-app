package tech.csm.dto;

import java.time.LocalDateTime;

import tech.csm.entity.ApplicationDocumentEntity;

/** A document of an application. {@code url} streams the file to an owner/admin only. */
public record ApplicationDocumentResponse(Integer id, String type, String typeName, String url,
		String originalName, boolean verified, LocalDateTime createdAt) {

	public static String urlFor(Integer documentId) {
		return documentId == null ? null : "/api/applications/documents/" + documentId + "/file";
	}

	public static ApplicationDocumentResponse from(ApplicationDocumentEntity d) {
		return new ApplicationDocumentResponse(d.id(), d.documentTypeCode(), d.documentTypeName(),
				urlFor(d.id()), d.originalName(), d.verified(), d.createdAt());
	}
}
