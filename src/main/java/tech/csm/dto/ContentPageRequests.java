package tech.csm.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** Request bodies of the page endpoints. */
public final class ContentPageRequests {

	private ContentPageRequests() {
	}

	/**
	 * Create the page (first save of a new slug) or save a new version of it. {@code published} defaults to true.
	 * {@code notifyTenants} (default false) tells every resident tenant that the rules changed; only the "rules" page can.
	 */
	public record SavePageRequest(
			@NotBlank(message = "A title is required") @Size(min = 3, max = 200, message = "The title must be 3 to 200 characters") String title,
			@NotBlank(message = "The page text is required") @Size(min = 5, max = 100000, message = "The page text must be 5 to 100000 characters") String body,
			Boolean published, Boolean notifyTenants) {
	}
}
