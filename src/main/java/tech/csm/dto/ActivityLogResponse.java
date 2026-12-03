package tech.csm.dto;

import java.time.LocalDateTime;

import tech.csm.entity.ActivityLog;

/** One audit-log entry. */
public record ActivityLogResponse(Long id, Integer userId, String userName, String action, String refType,
		Integer refId, String before, String after, String ip, LocalDateTime createdAt) {

	public static ActivityLogResponse from(ActivityLog a) {
		return new ActivityLogResponse(a.id(), a.userId(), a.userName(), a.action(), a.refType(), a.refId(),
				a.before(), a.after(), a.ip(), a.createdAt());
	}
}
