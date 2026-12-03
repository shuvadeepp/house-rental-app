package tech.csm.entity;

import java.time.LocalDateTime;

/**
 * A t_notification row with its template text, variable names, channel, status and recipient.
 * {@code optIn} is false when the recipient turned WhatsApp messages off.
 */
public record NotificationEntity(Long id, Integer userId, String userName, String phone, String templateCode,
		String templateBody, String templateVariables, String payload, Integer channelId, String channelCode,
		String refType, Integer refId, Integer statusId, String statusCode, String statusName,
		String providerMessageId, String error, LocalDateTime sentAt, LocalDateTime createdAt, boolean optIn) {
}
