package tech.csm.util;

import tools.jackson.databind.json.JsonMapper;

/** Turns a small object (such as the occupants list) into the JSON text a procedure parameter expects. */
public final class JsonText {

	private static final JsonMapper MAPPER = JsonMapper.builder().build();

	private JsonText() {
	}

	/** Null stays null so the procedure sees "no value". */
	public static String of(Object value) {
		return value == null ? null : MAPPER.writeValueAsString(value);
	}
}
