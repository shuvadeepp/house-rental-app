package tech.csm.entity;

import java.time.LocalDateTime;

/**
 * A version of an editable page. {@code body} is null in lists. {@code acknowledgedAt} is null unless the tenant
 * acknowledged this version (and always null when no tenant was asked about).
 */
public record ContentPageEntity(Integer id, String slug, String title, String body, Integer version, boolean current,
		boolean published, Integer bodyLength, Integer updatedBy, String updatedByName, LocalDateTime createdAt,
		LocalDateTime updatedAt, LocalDateTime acknowledgedAt, Integer ackCount) {
}
