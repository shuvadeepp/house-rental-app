package tech.csm.entity;

import java.time.LocalDateTime;

/** A rent agreement template. {@code body} is null in lists (only {@code bodyLength} is given). */
public record AgreementTemplateEntity(Integer id, String name, Integer version, boolean isDefault, boolean active,
		Integer bodyLength, String body, LocalDateTime createdAt, LocalDateTime updatedAt) {
}
