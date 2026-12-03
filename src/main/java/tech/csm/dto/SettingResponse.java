package tech.csm.dto;

import java.time.LocalDateTime;

import tech.csm.entity.Setting;

/** One business setting. */
public record SettingResponse(Integer id, String key, String value, String description, LocalDateTime updatedAt) {

	public static SettingResponse from(Setting s) {
		return new SettingResponse(s.id(), s.key(), s.value(), s.description(), s.updatedAt());
	}
}
