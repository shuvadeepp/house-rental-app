package tech.csm.dto;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import jakarta.validation.Valid;
import jakarta.validation.constraints.Email;
import jakarta.validation.constraints.Future;
import jakarta.validation.constraints.FutureOrPresent;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Request bodies of the application endpoints. */
public final class ApplicationRequests {

	private ApplicationRequests() {
	}

	/** A person who will live in the unit. The field names are also the keys read by the stored procedure. */
	public record OccupantRequest(
			@NotBlank(message = "Occupant name is required") @Size(max = 150, message = "Occupant name is too long (max 150)") String name,
			@Size(max = 50, message = "Relation is too long (max 50)") String relation,
			@Min(value = 0, message = "Age cannot be negative") @Max(value = 120, message = "Age must be at most 120") Integer age) {
	}

	/** JSON part "data" of the multipart request that submits an application. */
	public record SubmitApplicationRequest(
			@NotNull(message = "Unit is required") Integer unitId,
			@NotBlank(message = "Name is required") @Size(max = 150, message = "Name is too long (max 150)") String applicantName,
			@NotBlank(message = "Phone is required") @Pattern(regexp = AuthRequests.PHONE_REGEX, message = AuthRequests.PHONE_MESSAGE) String phone,
			@Email(message = "Email is not valid") @Size(max = 150, message = "Email is too long (max 150)") String email,
			@Size(max = 150, message = "Occupation is too long (max 150)") String occupation,
			@Size(max = 150, message = "Employer is too long (max 150)") String employer,
			@NotNull(message = "Number of family members is required") @Min(value = 1, message = "Family members must be at least 1") @Max(value = 20, message = "Family members must be at most 20") Integer familyMembers,
			Boolean hasPets,
			@NotNull(message = "Preferred move-in date is required") @FutureOrPresent(message = "Move-in date cannot be in the past") LocalDate preferredMoveIn,
			@Min(value = 1, message = "Expected stay must be at least 1 month") @Max(value = 120, message = "Expected stay must be at most 120 months") Integer expectedStayMonths,
			@Size(max = 2000, message = "Message is too long (max 2000)") String message,
			@Size(max = 10, message = "At most 10 occupants") List<@Valid OccupantRequest> occupants) {
	}

	public record MockPayRequest(
			@NotBlank(message = "Phone is required") @Pattern(regexp = AuthRequests.PHONE_REGEX, message = AuthRequests.PHONE_MESSAGE) String phone) {
	}

	public record ScheduleVisitRequest(
			@NotNull(message = "Visit date and time is required") @Future(message = "The visit must be in the future") LocalDateTime visitAt,
			@Size(max = 2000, message = "Note is too long (max 2000)") String note) {
	}

	/** {@code startDate} is optional: it defaults to the applicant's preferred move-in date. */
	public record ApproveRequest(LocalDate startDate,
			@Size(max = 2000, message = "Note is too long (max 2000)") String note) {
	}

	public record RejectRequest(
			@NotBlank(message = "A reason is required") @Size(max = 1000, message = "Reason is too long (max 1000)") String reason) {
	}

	public record WithdrawRequest(@Size(max = 1000, message = "Note is too long (max 1000)") String note) {
	}

	/** The owner records an advance paid in cash, by UPI, or by bank transfer (method ids 4, 1, 5; 7 = other). */
	public record AdvancePaymentRequest(
			@NotNull(message = "Payment method is required") Integer methodId,
			@Size(max = 100, message = "Reference is too long (max 100)") String referenceNo) {
	}

	public record RefundRequest(
			@NotNull(message = "Refund method is required") Integer methodId,
			@Size(max = 100, message = "Reference is too long (max 100)") String referenceNo) {
	}
}
