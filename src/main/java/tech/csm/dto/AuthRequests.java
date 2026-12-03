package tech.csm.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Request bodies of the /api/auth endpoints. */
public final class AuthRequests {

	/** Accepts typical Indian formats; the service strips it to digits. */
	public static final String PHONE_REGEX = "^\\+?[0-9][0-9 \\-]{8,17}$";
	public static final String PHONE_MESSAGE = "Phone must be a valid number (10 to 15 digits)";

	private AuthRequests() {
	}

	/** {@code loginId} is the username or the phone number of an owner/admin. */
	public record LoginRequest(
			@NotBlank(message = "Username or phone is required") @Size(max = 50, message = "Username or phone is too long") String loginId,
			@NotBlank(message = "Password is required") @Size(max = 100, message = "Password is too long") String password) {
	}

	public record OtpRequest(
			@NotBlank(message = "Phone is required") @Pattern(regexp = PHONE_REGEX, message = PHONE_MESSAGE) String phone) {
	}

	public record OtpVerifyRequest(
			@NotBlank(message = "Phone is required") @Pattern(regexp = PHONE_REGEX, message = PHONE_MESSAGE) String phone,
			@NotBlank(message = "OTP is required") @Pattern(regexp = "^[0-9]{4,8}$", message = "OTP must be 4 to 8 digits") String otp) {
	}

	public record RefreshRequest(
			@NotBlank(message = "Refresh token is required") @Size(max = 200, message = "Refresh token is too long") String refreshToken) {
	}

	public record ChangePasswordRequest(
			@NotBlank(message = "Current password is required") String currentPassword,
			@NotBlank(message = "New password is required") @Size(min = 8, max = 100, message = "New password must be 8 to 100 characters") String newPassword) {
	}
}
