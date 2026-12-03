package tech.csm.entity;

import java.time.LocalDateTime;

/**
 * A t_unit_photo row. {@code publicVisible} is only filled when the photo is read by id: it says
 * whether the unit is currently on the public listing (which decides who may download the file).
 */
public record UnitPhotoEntity(Integer id, Integer unitId, String filePath, String caption, Integer sortOrder,
		boolean cover, LocalDateTime createdAt, boolean publicVisible) {
}
