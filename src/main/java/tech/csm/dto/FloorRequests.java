package tech.csm.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.PositiveOrZero;
import jakarta.validation.constraints.Size;

/** Request bodies of the /api/floors endpoints. */
public final class FloorRequests {

	private FloorRequests() {
	}

	public record CreateFloorRequest(
			@NotBlank(message = "Floor name is required") @Size(max = 50, message = "Floor name is too long (max 50)") String name,
			@PositiveOrZero(message = "Sort order cannot be negative") Integer sortOrder,
			Boolean ownerOccupied) {
	}

	public record UpdateFloorRequest(
			@NotBlank(message = "Floor name is required") @Size(max = 50, message = "Floor name is too long (max 50)") String name,
			@PositiveOrZero(message = "Sort order cannot be negative") Integer sortOrder,
			Boolean ownerOccupied, Boolean active) {
	}
}
