package tech.csm.dto;

import java.time.LocalDateTime;

import com.fasterxml.jackson.annotation.JsonInclude;

import tech.csm.entity.AgreementTemplateEntity;

/** A template. {@code body} is only in the detail, not in the list. */
public record AgreementTemplateResponse(Integer id, String name, Integer version, boolean isDefault, boolean active,
		Integer bodyLength, @JsonInclude(JsonInclude.Include.NON_NULL) String body, LocalDateTime createdAt,
		LocalDateTime updatedAt) {

	public static AgreementTemplateResponse from(AgreementTemplateEntity t) {
		return new AgreementTemplateResponse(t.id(), t.name(), t.version(), t.isDefault(), t.active(), t.bodyLength(),
				t.body(), t.createdAt(), t.updatedAt());
	}
}
