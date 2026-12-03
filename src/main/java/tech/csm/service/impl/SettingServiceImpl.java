package tech.csm.service.impl;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

import org.springframework.stereotype.Service;

import tech.csm.dto.AuthUser;
import tech.csm.dto.SettingResponse;
import tech.csm.entity.Setting;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.repository.SettingRepository;
import tech.csm.service.SettingService;

@Service
public class SettingServiceImpl implements SettingService {

	private final SettingRepository settingRepository;

	public SettingServiceImpl(SettingRepository settingRepository) {
		this.settingRepository = settingRepository;
	}

	@Override
	public List<SettingResponse> list() {
		return settingRepository.findAll().stream().map(SettingResponse::from).toList();
	}

	@Override
	public SettingResponse get(String key) {
		return settingRepository.findByKey(normalise(key)).map(SettingResponse::from)
				.orElseThrow(() -> new ResourceNotFoundException("Setting not found"));
	}

	@Override
	public Map<String, String> publicSettings() {
		Map<String, String> result = new LinkedHashMap<>();
		for (Setting setting : settingRepository.findPublic()) {
			result.put(setting.key(), setting.value() == null ? "" : setting.value());
		}
		return result;
	}

	@Override
	public SettingResponse update(String key, String value, AuthUser actor) {
		String normalised = normalise(key);
		settingRepository.update(normalised, value, actor.userId()).orThrow();
		return get(normalised);
	}

	private static String normalise(String key) {
		return key == null ? "" : key.trim().toUpperCase(Locale.ROOT);
	}
}
