package tech.csm.dto;

/** Returned by login, OTP verify and refresh. */
public record AuthResponse(String accessToken, String refreshToken, String tokenType, long expiresInSeconds,
		UserResponse user) {
}
