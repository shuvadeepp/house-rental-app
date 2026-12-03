package tech.csm.entity;

import java.time.LocalDateTime;

/** A t_activity_log audit row. */
public record ActivityLog(Long id, Integer userId, String userName, String action, String refType, Integer refId,
		String before, String after, String ip, LocalDateTime createdAt) {
}
