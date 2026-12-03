package tech.csm.dto;

import tech.csm.entity.NotificationSummaryEntity;

/** How many notifications are in each state. */
public record NotificationSummaryResponse(long total, long queued, long sent, long delivered, long read,
		long failed) {

	public static NotificationSummaryResponse from(NotificationSummaryEntity s) {
		return new NotificationSummaryResponse(s.total(), s.queued(), s.sent(), s.delivered(), s.read(), s.failed());
	}
}
