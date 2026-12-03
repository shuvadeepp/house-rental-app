package tech.csm.dto;

import java.time.LocalDateTime;

import tech.csm.entity.UnitPhotoEntity;

/** One photo. {@code url} is a path on this API that streams the image. */
public record UnitPhotoResponse(Integer id, Integer unitId, String url, String caption, Integer sortOrder,
		boolean cover, LocalDateTime createdAt) {

	public static String urlFor(Integer photoId) {
		return photoId == null ? null : "/api/unit-photos/" + photoId + "/file";
	}

	public static UnitPhotoResponse from(UnitPhotoEntity p) {
		return new UnitPhotoResponse(p.id(), p.unitId(), urlFor(p.id()), p.caption(), p.sortOrder(), p.cover(),
				p.createdAt());
	}
}
