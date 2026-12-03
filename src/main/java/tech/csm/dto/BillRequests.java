package tech.csm.dto;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.YearMonth;
import java.util.List;

import jakarta.validation.Valid;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Digits;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotEmpty;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** Request bodies of the bill and payment endpoints. */
public final class BillRequests {

	private BillRequests() {
	}

	/** {@code month} like "2026-12". Missing means the current month. */
	public record GenerateBillsRequest(YearMonth month) {
	}

	/** The owner records cash (4), UPI (1), bank transfer (5) or other (7) received for a bill. */
	public record RecordPaymentRequest(
			@NotNull(message = "Amount is required") @DecimalMin(value = "1.00", message = "The amount must be at least 1.00") @Digits(integer = 8, fraction = 2, message = "Amount has too many digits") BigDecimal amount,
			@NotNull(message = "Payment method is required") Integer methodId,
			@Size(max = 100, message = "Reference is too long (max 100)") String referenceNo,
			LocalDate paidOn) {
	}

	/** typeId: 3 Electricity, 4 Water, 5 Damage charge, 8 Adjustment (may be negative), 9 Other. */
	public record AddBillItemRequest(
			@NotNull(message = "Item type is required") Integer typeId,
			@NotBlank(message = "Description is required") @Size(max = 255, message = "Description is too long (max 255)") String description,
			@NotNull(message = "Amount is required") @Digits(integer = 8, fraction = 2, message = "Amount has too many digits") BigDecimal amount) {
	}

	public record ManualBillItem(
			@NotNull(message = "Item type is required") Integer typeId,
			@NotBlank(message = "Description is required") @Size(max = 255, message = "Description is too long (max 255)") String description,
			@NotNull(message = "Amount is required") @Digits(integer = 8, fraction = 2, message = "Amount has too many digits") BigDecimal amount) {
	}

	/**
	 * A one-off bill (pro-rated rent, electricity...). {@code billDate} must not be the 1st of a month and
	 * defaults to today; {@code dueDate} defaults to 7 days after it.
	 */
	public record ManualBillRequest(
			@NotNull(message = "Tenancy is required") Integer tenancyId,
			LocalDate billDate, LocalDate dueDate,
			@NotEmpty(message = "At least one item is required") @Size(max = 20, message = "At most 20 items") List<@Valid ManualBillItem> items,
			@Size(max = 2000, message = "Notes are too long (max 2000)") String notes) {
	}

	public record CancelBillRequest(
			@NotBlank(message = "A reason is required") @Size(max = 500, message = "Reason is too long (max 500)") String reason) {
	}

	/** {@code amount} is optional: leave it out to pay everything that is due. Part payments are allowed. */
	public record CreateOrderRequest(
			@DecimalMin(value = "1.00", message = "The minimum payment is 1.00") @Digits(integer = 8, fraction = 2, message = "Amount has too many digits") BigDecimal amount) {
	}

	/**
	 * Result of the DEMO checkout. {@code success} false simulates a failed/cancelled payment.
	 * {@code methodId} is only for show: 1 UPI, 2 Card, 3 Net banking (default UPI).
	 */
	public record MockConfirmRequest(
			@NotNull(message = "success is required") Boolean success, Integer methodId) {
	}
}
