package tech.csm.constants;

import java.util.Locale;

import tech.csm.exception.ResourceNotFoundException;

/**
 * Lookup masters served by the generic master procedures. The name of each
 * constant is exactly the key understood by USP_MASTER_* (whitelisted there too).
 * In URLs a master is written in kebab-case, e.g. {@code damage-category}.
 */
public enum MasterKey {
	ROLE, TENANCY_STATUS, UNIT_STATUS, APPLICATION_STATUS, BILL_STATUS, PAYMENT_STATUS, PAYMENT_METHOD,
	PAYMENT_PURPOSE, BILL_ITEM_TYPE, DAMAGE_STATUS, DAMAGE_SEVERITY, DAMAGE_CATEGORY, COST_BEARER, DOCUMENT_TYPE,
	NOTIFICATION_CHANNEL, NOTIFICATION_STATUS;

	public static MasterKey fromPath(String path) {
		if (path == null) {
			throw new ResourceNotFoundException("Unknown master");
		}
		String normalised = path.trim().toUpperCase(Locale.ROOT).replace('-', '_');
		try {
			return MasterKey.valueOf(normalised);
		} catch (IllegalArgumentException ex) {
			throw new ResourceNotFoundException("Unknown master: " + path);
		}
	}

	/** Only these masters accept new rows and soft deletes (mirrors UFN_MASTER_IS_EXTENSIBLE). */
	public boolean isExtensible() {
		return this == DAMAGE_CATEGORY || this == DOCUMENT_TYPE;
	}
}
