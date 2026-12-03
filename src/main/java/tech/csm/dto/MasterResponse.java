package tech.csm.dto;

import java.time.LocalDateTime;

import tech.csm.entity.MasterItem;

/** A lookup master row. */
public record MasterResponse(Integer id, String code, String name, Integer sortOrder, boolean active,
		LocalDateTime createdAt, LocalDateTime updatedAt) {

	public static MasterResponse from(MasterItem m) {
		return new MasterResponse(m.id(), m.code(), m.name(), m.sortOrder(), m.active(), m.createdAt(),
				m.updatedAt());
	}
}
