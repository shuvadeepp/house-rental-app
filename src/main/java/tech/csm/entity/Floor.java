package tech.csm.entity;

import java.time.LocalDateTime;

/** An m_floor row with the number of active units on it. */
public record Floor(Integer id, String name, Integer sortOrder, boolean ownerOccupied, boolean active,
		Integer unitCount, LocalDateTime createdAt, LocalDateTime updatedAt) {
}
