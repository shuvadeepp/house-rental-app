package tech.csm.dto;

import java.math.BigDecimal;
import java.time.LocalDate;

import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** Request bodies of the tenancy endpoints. */
public final class TenancyRequests {

	private TenancyRequests() {
	}

	/**
	 * The owner gives notice for a tenant. {@code moveOutDate} is optional: leave it out for today + the tenancy's
	 * advance months (the same rule as the tenant's own button).
	 */
	public record OwnerNoticeRequest(LocalDate moveOutDate,
			@Size(max = 500, message = "Note is too long (max 500)") String note) {
	}

	public record ChangeMoveOutRequest(@NotNull(message = "The new move-out date is required") LocalDate moveOutDate,
			@NotBlank(message = "A reason is required") @Size(max = 500, message = "Reason is too long (max 500)") String reason) {
	}

	/** {@code inspectedOn} defaults to today. Notes are required when damage was found. */
	public record InspectionRequest(LocalDate inspectedOn,
			@NotNull(message = "Say whether damage was found") Boolean damageFound,
			@Size(max = 2000, message = "Notes are too long (max 2000)") String notes) {
	}

	/** methodId: 1 UPI, 4 Cash, 5 Bank transfer, 7 Other. */
	public record RefundRequest(
			@NotNull(message = "Amount is required") @DecimalMin(value = "1.00", message = "The amount must be at least 1.00") @Digits(integer = 8, fraction = 2, message = "Amount has too many digits") BigDecimal amount,
			@NotNull(message = "Refund method is required") Integer methodId,
			@Size(max = 100, message = "Reference is too long (max 100)") String referenceNo) {
	}
}
