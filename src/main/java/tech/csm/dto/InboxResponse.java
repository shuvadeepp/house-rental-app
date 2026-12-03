package tech.csm.dto;

import java.time.LocalDateTime;
import java.util.List;

/** A user's own messages. {@code unreadCount} counts every unread message, not only this page. */
public record InboxResponse(List<Message> items, int page, int size, long totalRows, int totalPages,
		int unreadCount) {

	/** One message in the inbox. {@code refType}/{@code refId} say what it is about (BILL, APPLICATION...). */
	public record Message(Long id, String title, String message, boolean read, String refType, Integer refId,
			LocalDateTime createdAt) {
	}
}
