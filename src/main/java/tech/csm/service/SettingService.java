package tech.csm.service;

import java.util.List;
import java.util.Map;

import tech.csm.dto.AuthUser;
import tech.csm.dto.SettingResponse;

public interface SettingService {

	List<SettingResponse> list();

	SettingResponse get(String key);

	/** Key/value pairs that are safe to show without logging in. */
	Map<String, String> publicSettings();

	SettingResponse update(String key, String value, AuthUser actor);
}
