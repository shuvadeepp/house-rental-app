package tech.csm.dto;

import java.math.BigDecimal;
import java.util.List;

import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.PositiveOrZero;
import jakarta.validation.constraints.Size;

/** Request bodies of the /api/units endpoints. */
public final class UnitRequests {

	private UnitRequests() {
	}

	public record CreateUnitRequest(
			@NotBlank(message = "Code is required") @Pattern(regexp = "^[A-Za-z0-9][A-Za-z0-9_-]{1,19}$", message = "Code must be 2-20 characters: letters, digits, underscore, hyphen") String code,
			@NotBlank(message = "Name is required") @Size(max = 100, message = "Name is too long (max 100)") String name,
			@Size(max = 5000, message = "Description is too long (max 5000)") String description,
			@NotNull(message = "Floor is required") Integer floorId,
			@NotNull(message = "Bedrooms is required") @Min(value = 0, message = "Bedrooms cannot be negative") @Max(value = 20, message = "Bedrooms must be at most 20") Integer bedrooms,
			@NotNull(message = "Bathrooms is required") @Min(value = 0, message = "Bathrooms cannot be negative") @Max(value = 20, message = "Bathrooms must be at most 20") Integer bathrooms,
			@Min(value = 1, message = "Area must be at least 1 sq ft") @Max(value = 100000, message = "Area must be at most 100000 sq ft") Integer areaSqft,
			@NotNull(message = "Monthly rent is required") @DecimalMin(value = "0.01", message = "Monthly rent must be greater than 0") @Digits(integer = 8, fraction = 2, message = "Monthly rent has too many digits") BigDecimal monthlyRent,
			@PositiveOrZero(message = "Maintenance cannot be negative") @Digits(integer = 8, fraction = 2, message = "Maintenance has too many digits") BigDecimal maintenance,
			@PositiveOrZero(message = "Security deposit cannot be negative") @Digits(integer = 8, fraction = 2, message = "Security deposit has too many digits") BigDecimal securityDeposit,
			@Min(value = 1, message = "Advance must be at least 1 month") @Max(value = 12, message = "Advance must be at most 12 months") Integer advanceMonths,
			@Size(max = 30, message = "At most 30 amenities") List<@NotBlank(message = "An amenity cannot be blank") @Size(max = 60, message = "An amenity is too long (max 60)") String> amenities) {
	}

	/** The code never changes after creation. */
	public record UpdateUnitRequest(
			@NotBlank(message = "Name is required") @Size(max = 100, message = "Name is too long (max 100)") String name,
			@Size(max = 5000, message = "Description is too long (max 5000)") String description,
			@NotNull(message = "Floor is required") Integer floorId,
			@NotNull(message = "Bedrooms is required") @Min(value = 0, message = "Bedrooms cannot be negative") @Max(value = 20, message = "Bedrooms must be at most 20") Integer bedrooms,
			@NotNull(message = "Bathrooms is required") @Min(value = 0, message = "Bathrooms cannot be negative") @Max(value = 20, message = "Bathrooms must be at most 20") Integer bathrooms,
			@Min(value = 1, message = "Area must be at least 1 sq ft") @Max(value = 100000, message = "Area must be at most 100000 sq ft") Integer areaSqft,
			@NotNull(message = "Monthly rent is required") @DecimalMin(value = "0.01", message = "Monthly rent must be greater than 0") @Digits(integer = 8, fraction = 2, message = "Monthly rent has too many digits") BigDecimal monthlyRent,
			@PositiveOrZero(message = "Maintenance cannot be negative") @Digits(integer = 8, fraction = 2, message = "Maintenance has too many digits") BigDecimal maintenance,
			@PositiveOrZero(message = "Security deposit cannot be negative") @Digits(integer = 8, fraction = 2, message = "Security deposit has too many digits") BigDecimal securityDeposit,
			@Min(value = 1, message = "Advance must be at least 1 month") @Max(value = 12, message = "Advance must be at most 12 months") Integer advanceMonths,
			@Size(max = 30, message = "At most 30 amenities") List<@NotBlank(message = "An amenity cannot be blank") @Size(max = 60, message = "An amenity is too long (max 60)") String> amenities) {
	}

	/** 1 = AVAILABLE, 2 = OCCUPIED, 3 = NOT_FOR_RENT (see /api/masters/unit-status/dropdown). */
	public record UnitStatusRequest(@NotNull(message = "statusId is required") Integer statusId) {
	}

	public record UnitListingRequest(@NotNull(message = "listed is required") Boolean listed) {
	}

	public record PhotoUpdateRequest(
			@Size(max = 150, message = "Caption is too long (max 150)") String caption,
			@PositiveOrZero(message = "Sort order cannot be negative") @Max(value = 1000, message = "Sort order must be at most 1000") Integer sortOrder) {
	}
}
