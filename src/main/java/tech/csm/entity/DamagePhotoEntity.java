package tech.csm.entity;

import java.time.LocalDateTime;

/** A damage photo. {@code filePath} is only filled when the photo is fetched by id (never in lists). */
public record DamagePhotoEntity(Integer id, Integer requestId, String stage, Integer uploadedBy,
		String uploadedByName, String filePath, LocalDateTime createdAt) {
}
