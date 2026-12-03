package tech.csm.util;

/** Brings phone numbers to one canonical digits-only form before they reach the database. */
public final class PhoneUtil {

	private PhoneUtil() {
	}

	/**
	 * Keeps digits only, then drops an Indian country code (91) or a leading zero
	 * so "+91 98765-43210", "098765 43210" and "9876543210" are the same login.
	 */
	public static String normalize(String raw) {
		if (raw == null) {
			return null;
		}
		String digits = raw.replaceAll("[^0-9]", "");
		if (digits.length() == 12 && digits.startsWith("91")) {
			return digits.substring(2);
		}
		if (digits.length() == 11 && digits.startsWith("0")) {
			return digits.substring(1);
		}
		return digits;
	}

	/** Hides the middle of a number for log lines, e.g. 98****3210. */
	public static String mask(String phone) {
		if (phone == null || phone.length() < 6) {
			return "****";
		}
		return phone.substring(0, 2) + "****" + phone.substring(phone.length() - 4);
	}
}
