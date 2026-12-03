package tech.csm.service;

import java.time.LocalDate;

import tech.csm.dto.AuthUser;
import tech.csm.dto.DispatchResponse;
import tech.csm.dto.InboxResponse;
import tech.csm.dto.NotificationResponse;
import tech.csm.dto.NotificationSummaryResponse;
import tech.csm.dto.PageResponse;

public interface NotificationService {

	// ---- owner / admin
	PageResponse<NotificationResponse> list(int page, int size, String search, Integer statusId, Integer channelId,
			String templateCode, Integer userId, String refType, LocalDate from, LocalDate to);

	NotificationResponse get(long id);

	NotificationSummaryResponse summary();

	/** A FAILED message goes back to the queue. */
	NotificationResponse retry(long id, AuthUser actor);

	/** Every FAILED message of the last 7 days goes back to the queue. Returns how many. */
	int retryFailed(AuthUser actor);

	// ---- the dispatcher
	/** Sends up to one batch of queued messages. Safe to call from several servers at once. */
	DispatchResponse dispatch();

	// ---- every signed-in user: their own inbox
	InboxResponse inbox(int userId, int page, int size, boolean unreadOnly);

	int unreadCount(int userId);

	void markRead(long id, int userId);

	int markAllRead(int userId);
}
