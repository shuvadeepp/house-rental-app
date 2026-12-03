package tech.csm.entity;

/** How many notifications are in each state. */
public record NotificationSummaryEntity(long total, long queued, long sent, long delivered, long read, long failed) {
}
