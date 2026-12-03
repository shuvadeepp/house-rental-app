package tech.csm.entity;

/** Counters for the owner dashboard cards. */
public record ApplicationSummaryEntity(long total, long pending, long visitScheduled, long approved, long rejected,
		long withdrawn, long openAdvancePaid, long openAdvanceUnpaid, long refundsDue) {
}
