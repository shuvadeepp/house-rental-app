package tech.csm.dto;

import java.time.LocalDate;

/** How many bills a run created. Running the same month again is safe: it reports alreadyBilled. */
public record GenerateBillsResponse(LocalDate month, int created, int alreadyBilled, int paidFromAdvance,
		String message) {
}
