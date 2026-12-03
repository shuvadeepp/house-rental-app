package tech.csm.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.PositiveOrZero;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Request bodies of the /api/masters endpoints. */
public final class MasterRequests {

	private MasterRequests() {
	}

	public record CreateMasterRequest(
			@NotBlank(message = "Code is required") @Pattern(regexp = "^[A-Za-z][A-Za-z0-9_]{1,29}$", message = "Code must be 2-30 characters: letters, digits, underscore, starting with a letter") String code,
			@NotBlank(message = "Name is required") @Size(max = 100, message = "Name is too long (max 100)") String name,
			@PositiveOrZero(message = "Sort order cannot be negative") Integer sortOrder) {
	}

	/** The code is never editable because logic may depend on it. */
	public record UpdateMasterRequest(
			@NotBlank(message = "Name is required") @Size(max = 100, message = "Name is too long (max 100)") String name,
			@PositiveOrZero(message = "Sort order cannot be negative") Integer sortOrder,
			Boolean active) {
	}
}
