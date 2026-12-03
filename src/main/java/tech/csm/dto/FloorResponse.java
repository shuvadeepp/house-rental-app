package tech.csm.dto;

import java.time.LocalDateTime;

import tech.csm.entity.Floor;

/** A floor of the house. */
public record FloorResponse(Integer id, String name, Integer sortOrder, boolean ownerOccupied, boolean active,
		Integer unitCount, LocalDateTime createdAt, LocalDateTime updatedAt) {

	public static FloorResponse from(Floor f) {
		return new FloorResponse(f.id(), f.name(), f.sortOrder(), f.ownerOccupied(), f.active(), f.unitCount(),
				f.createdAt(), f.updatedAt());
	}
}
