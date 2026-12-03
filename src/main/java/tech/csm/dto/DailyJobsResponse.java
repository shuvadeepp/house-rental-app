package tech.csm.dto;

import java.time.LocalDate;

/** What the nightly job did. The owner can also trigger it by hand (it is safe to repeat). */
public record DailyJobsResponse(LocalDate asOf, int billsCreated, int billsAlreadyBilled, int billsFromAdvance,
		int markedOverdue, int remindersQueued) {
}
