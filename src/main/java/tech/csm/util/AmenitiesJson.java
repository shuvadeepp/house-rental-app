package tech.csm.util;

import java.util.Collections;
import java.util.List;

import tools.jackson.core.type.TypeReference;
import tools.jackson.databind.json.JsonMapper;

/** Converts the amenities list to and from the JSON text stored in m_unit.jsn_amenities. */
public final class AmenitiesJson {

	private static final JsonMapper MAPPER = JsonMapper.builder().build();
	private static final TypeReference<List<String>> LIST_OF_STRINGS = new TypeReference<>() {
	};

	private AmenitiesJson() {
	}

	/** Null or an empty list is stored as NULL. */
	public static String toJson(List<String> amenities) {
		if (amenities == null || amenities.isEmpty()) {
			return null;
		}
		List<String> cleaned = amenities.stream().map(String::trim).filter(a -> !a.isEmpty()).distinct().toList();
		return cleaned.isEmpty() ? null : MAPPER.writeValueAsString(cleaned);
	}

	/** Bad or missing JSON gives an empty list rather than an error. */
	public static List<String> fromJson(String json) {
		if (json == null || json.isBlank()) {
			return Collections.emptyList();
		}
		try {
			return MAPPER.readValue(json, LIST_OF_STRINGS);
		} catch (RuntimeException ex) {
			return Collections.emptyList();
		}
	}
}
