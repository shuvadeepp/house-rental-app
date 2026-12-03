package tech.csm.dto;

import tech.csm.entity.ApplicationSummaryEntity;

/** Counters for the owner dashboard cards. */
public record ApplicationSummaryResponse(long total, long pending, long visitScheduled, long approved,
		long rejected, long withdrawn, long openAdvancePaid, long openAdvanceUnpaid, long refundsDue) {

	public static ApplicationSummaryResponse from(ApplicationSummaryEntity s) {
		return new ApplicationSummaryResponse(s.total(), s.pending(), s.visitScheduled(), s.approved(),
				s.rejected(), s.withdrawn(), s.openAdvancePaid(), s.openAdvanceUnpaid(), s.refundsDue());
	}
}
