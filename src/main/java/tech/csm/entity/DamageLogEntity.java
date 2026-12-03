package tech.csm.entity;

import java.time.LocalDateTime;

/** One step in the history of a damage request. {@code fromCode} is null for the first entry. */
public record DamageLogEntity(Integer id, String fromCode, String fromName, String toCode, String toName,
		String comment, Integer changedBy, String changedByName, LocalDateTime createdAt) {
}
