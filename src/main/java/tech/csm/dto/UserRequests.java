package tech.csm.dto;

import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Request bodies of the /api/users endpoints. */
public final class UserRequests {

	/** Starts with a letter so a username can never be mistaken for a phone number. */
	public static final String USERNAME_REGEX = "^[A-Za-z][A-Za-z0-9._-]{2,49}$";
	public static final String USERNAME_MESSAGE = "Username must start with a letter and be 3 to 50 characters (letters, digits, . _ -)";

	private UserRequests() {
	}

	/** Creates an ADMIN (owner only). The username is optional; the admin can always log in with the phone. */
	public record CreateAdminRequest(
			@NotBlank(message = "Name is required") @Size(max = 150, message = "Name is too long (max 150)") String name,
			@Pattern(regexp = USERNAME_REGEX, message = USERNAME_MESSAGE) String username,
			@NotBlank(message = "Phone is required") @Pattern(regexp = AuthRequests.PHONE_REGEX, message = AuthRequests.PHONE_MESSAGE) String phone,
			@Email(message = "Email is not valid") @Size(max = 150, message = "Email is too long (max 150)") String email,
			@NotBlank(message = "Password is required") @Size(min = 8, max = 100, message = "Password must be 8 to 100 characters") String password,
			Boolean whatsappOptIn) {
	}

	/** Creates a TENANT login (no password: tenants sign in with a phone OTP). */
	public record CreateTenantRequest(
			@NotBlank(message = "Name is required") @Size(max = 150, message = "Name is too long (max 150)") String name,
			@Pattern(regexp = USERNAME_REGEX, message = USERNAME_MESSAGE) String username,
			@NotBlank(message = "Phone is required") @Pattern(regexp = AuthRequests.PHONE_REGEX, message = AuthRequests.PHONE_MESSAGE) String phone,
			@Email(message = "Email is not valid") @Size(max = 150, message = "Email is too long (max 150)") String email,
			Boolean whatsappOptIn) {
	}

	public record UpdateUserRequest(
			@NotBlank(message = "Name is required") @Size(max = 150, message = "Name is too long (max 150)") String name,
			@Pattern(regexp = USERNAME_REGEX, message = USERNAME_MESSAGE) String username,
			@NotBlank(message = "Phone is required") @Pattern(regexp = AuthRequests.PHONE_REGEX, message = AuthRequests.PHONE_MESSAGE) String phone,
			@Email(message = "Email is not valid") @Size(max = 150, message = "Email is too long (max 150)") String email,
			Boolean whatsappOptIn) {
	}
}
