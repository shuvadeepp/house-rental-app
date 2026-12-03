package tech.csm.dto;

import java.time.LocalDateTime;

/**
 * A notification as the owner/admin see it. {@code message} is the text after the template was filled in.
 * {@code status} is QUEUED, SENT, DELIVERED, READ or FAILED; {@code error} explains a failure.
 */
public record NotificationResponse(Long id, String template, String title, String channel, Integer recipientUserId,
		String recipientName, String phone, String message, String status, String statusName,
		String providerMessageId, String error, String refType, Integer refId, LocalDateTime createdAt,
		LocalDateTime sentAt) {
}
