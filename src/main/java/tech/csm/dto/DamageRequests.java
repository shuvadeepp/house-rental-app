package tech.csm.dto;

import java.math.BigDecimal;

import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** Request bodies of the damage endpoints. */
public final class DamageRequests {

	private DamageRequests() {
	}

	/** The tenant reports an issue in their own home. Photos go up afterwards (POST .../{id}/photos). */
	public record TenantReportRequest(
			@NotNull(message = "Category is required") Integer categoryId,
			@NotBlank(message = "A title is required") @Size(min = 3, max = 200, message = "The title must be 3 to 200 characters") String title,
			@Size(max = 2000, message = "The description is too long (max 2000)") String description) {
	}

	/** The owner raises a request for any tenancy, e.g. after the room inspection (an ended tenancy is fine). */
	public record OwnerReportRequest(
			@NotNull(message = "Tenancy is required") Integer tenancyId,
			@NotNull(message = "Category is required") Integer categoryId,
			@NotBlank(message = "A title is required") @Size(min = 3, max = 200, message = "The title must be 3 to 200 characters") String title,
			@Size(max = 2000, message = "The description is too long (max 2000)") String description) {
	}

	/**
	 * The owner's decision, once. {@code severity}: MINOR (the tenant pays everything unless a share is given) or MAJOR
	 * (a share is required: 50, 80, 100... any 0 to 100). {@code estimatedAmount} is the total repair cost.
	 */
	public record DecisionRequest(
			@NotBlank(message = "Severity is required (MINOR or MAJOR)") String severity,
			@NotNull(message = "The estimated repair cost is required") @DecimalMin(value = "1.00", message = "The estimated cost must be at least 1.00") @Digits(integer = 8, fraction = 2, message = "Amount has too many digits") BigDecimal estimatedAmount,
			@DecimalMin(value = "0", message = "The tenant share cannot be below 0") @DecimalMax(value = "100", message = "The tenant share cannot be above 100") @Digits(integer = 3, fraction = 2, message = "The share can have at most 2 decimals") BigDecimal tenantSharePercent,
			@Size(max = 2000, message = "Note is too long (max 2000)") String note) {
	}

	public record RejectRequest(
			@NotBlank(message = "A reason is required") @Size(max = 1000, message = "Reason is too long (max 1000)") String reason) {
	}

	/** {@code status}: UNDER_REVIEW, IN_PROGRESS, RESOLVED or CLOSED. */
	public record StatusRequest(
			@NotBlank(message = "Status is required") String status,
			@Size(max = 1000, message = "Comment is too long (max 1000)") String comment) {
	}
}
