package tech.csm.util;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.util.Base64;
import java.util.HexFormat;

/** Random token and one-time-code helpers. Everything uses SecureRandom. */
public final class TokenUtil {

	private static final SecureRandom RANDOM = new SecureRandom();

	private TokenUtil() {
	}

	/** A 256-bit URL-safe refresh token. Only its SHA-256 is stored in the database. */
	public static String newRefreshToken() {
		byte[] bytes = new byte[32];
		RANDOM.nextBytes(bytes);
		return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
	}

	/** SHA-256 as 64 lower-case hex characters. Deterministic, so it can be looked up. */
	public static String sha256Hex(String value) {
		try {
			MessageDigest digest = MessageDigest.getInstance("SHA-256");
			return HexFormat.of().formatHex(digest.digest(value.getBytes(StandardCharsets.UTF_8)));
		} catch (NoSuchAlgorithmException ex) {
			throw new IllegalStateException("SHA-256 is not available", ex);
		}
	}

	/** A numeric code of the given length (1 to 9) with leading zeros kept. */
	public static String newNumericCode(int length) {
		int digits = Math.max(1, Math.min(length, 9));
		int bound = (int) Math.pow(10, digits);
		return String.format("%0" + digits + "d", RANDOM.nextInt(bound));
	}
}
