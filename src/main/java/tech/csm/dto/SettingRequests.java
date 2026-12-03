package tech.csm.dto;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** Request body of PUT /api/settings/{key}. */
public final class SettingRequests {

	private SettingRequests() {
	}

	/** The value is validated per key inside USP_SETTING_UPDATE. An empty string is allowed for some keys. */
	public record UpdateSettingRequest(
			@NotNull(message = "Value is required") @Size(max = 1000, message = "Value is too long (max 1000)") String value) {
	}
}
