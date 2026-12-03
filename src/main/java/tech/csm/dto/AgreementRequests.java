package tech.csm.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** Request bodies of the agreement endpoints. */
public final class AgreementRequests {

	private AgreementRequests() {
	}

	/**
	 * A template. The text may contain [placeholders] that are filled for each tenancy: [owner_name] [tenant_name]
	 * [tenant_phone] [unit] [unit_code] [start_date] [end_date] [rent] [maintenance] [advance] [advance_months]
	 * [deposit] [due_day] [billing_day].
	 */
	public record TemplateRequest(
			@NotBlank(message = "A name is required") @Size(min = 3, max = 150, message = "The name must be 3 to 150 characters") String name,
			@NotBlank(message = "The agreement text is required") @Size(min = 20, max = 50000, message = "The agreement text must be 20 to 50000 characters") String body) {
	}

	public record CreateTemplateRequest(
			@NotBlank(message = "A name is required") @Size(min = 3, max = 150, message = "The name must be 3 to 150 characters") String name,
			@NotBlank(message = "The agreement text is required") @Size(min = 20, max = 50000, message = "The agreement text must be 20 to 50000 characters") String body,
			Boolean makeDefault) {
	}

	/** Make a new agreement version for a tenancy from a template ({@code templateId} empty = the default one). */
	public record GenerateAgreementRequest(@NotNull(message = "Tenancy is required") Integer tenancyId,
			Integer templateId, @Size(max = 255, message = "The note is too long (max 255)") String note) {
	}

	/** Make a new agreement version for a tenancy with the owner's own text. */
	public record SaveAgreementRequest(@NotNull(message = "Tenancy is required") Integer tenancyId,
			@NotBlank(message = "The agreement text is required") @Size(min = 20, max = 50000, message = "The agreement text must be 20 to 50000 characters") String body,
			@Size(max = 255, message = "The note is too long (max 255)") String note) {
	}
}
