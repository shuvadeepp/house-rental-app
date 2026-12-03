package tech.csm.entity;

import java.time.LocalDateTime;

/** A row of any generic lookup master (m_role, m_damage_category, ...). */
public record MasterItem(Integer id, String code, String name, Integer sortOrder, boolean active,
		LocalDateTime createdAt, LocalDateTime updatedAt) {
}
