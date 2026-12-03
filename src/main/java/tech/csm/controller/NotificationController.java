package tech.csm.controller;

import java.time.LocalDate;
import java.util.Map;

import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.DispatchResponse;
import tech.csm.dto.InboxResponse;
import tech.csm.dto.NotificationResponse;
import tech.csm.dto.NotificationSummaryResponse;
import tech.csm.dto.PageResponse;
import tech.csm.service.NotificationService;

@RestController
@RequestMapping("/api/notifications")
@Tag(name = "Notifications", description = "The message queue (owner/admin) and every user's own inbox")
public class NotificationController {

	private final NotificationService notificationService;

	public NotificationController(NotificationService notificationService) {
		this.notificationService = notificationService;
	}

	// ------------------------------------------------------- owner / admin

	@GetMapping
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "All notifications, newest first, with the final message text. Filter by status (1 Queued, 2 Sent, 3 Delivered, 4 Read, 5 Failed), channel, template code, recipient, reference type, dates, text")
	public ResponseEntity<ApiResponse<PageResponse<NotificationResponse>>> list(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "20") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(required = false) String search, @RequestParam(required = false) Integer statusId,
			@RequestParam(required = false) Integer channelId, @RequestParam(required = false) String template,
			@RequestParam(required = false) Integer userId, @RequestParam(required = false) String refType,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
		return ResponseEntity.ok(ApiResponse.ok(
				notificationService.list(page, size, search, statusId, channelId, template, userId, refType, from, to)));
	}

	@GetMapping("/summary")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "How many notifications are queued, sent, delivered, read, failed")
	public ResponseEntity<ApiResponse<NotificationSummaryResponse>> summary() {
		return ResponseEntity.ok(ApiResponse.ok(notificationService.summary()));
	}

	@PostMapping("/dispatch")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Send the queued messages now (the server also does this every 30 seconds). The channels are logging stubs for now")
	public ResponseEntity<ApiResponse<DispatchResponse>> dispatch() {
		DispatchResponse result = notificationService.dispatch();
		return ResponseEntity.ok(ApiResponse.ok(result.claimed() + " message(s) taken, " + result.sent() + " sent, "
				+ result.failed() + " failed", result));
	}

	@PostMapping("/retry-failed")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Put every failed message of the last 7 days back in the queue")
	public ResponseEntity<ApiResponse<Map<String, Integer>>> retryFailed(@AuthenticationPrincipal AuthUser actor) {
		int count = notificationService.retryFailed(actor);
		return ResponseEntity.ok(ApiResponse.ok(count + " failed notification(s) queued again", Map.of("queued", count)));
	}

	// -------------------------------------------- every signed-in user: inbox

	@GetMapping("/mine")
	@PreAuthorize("isAuthenticated()")
	@Operation(summary = "My own messages (only those that were really sent to me), newest first, with the unread count")
	public ResponseEntity<ApiResponse<InboxResponse>> mine(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "20") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(defaultValue = "false") boolean unreadOnly, @AuthenticationPrincipal AuthUser me) {
		return ResponseEntity.ok(ApiResponse.ok(notificationService.inbox(me.userId(), page, size, unreadOnly)));
	}

	@GetMapping("/mine/unread-count")
	@PreAuthorize("isAuthenticated()")
	@Operation(summary = "How many of my messages are unread (for the bell icon)")
	public ResponseEntity<ApiResponse<Map<String, Integer>>> unreadCount(@AuthenticationPrincipal AuthUser me) {
		return ResponseEntity.ok(ApiResponse.ok(Map.of("count", notificationService.unreadCount(me.userId()))));
	}

	@PostMapping("/mine/read-all")
	@PreAuthorize("isAuthenticated()")
	@Operation(summary = "Mark all my messages as read")
	public ResponseEntity<ApiResponse<Map<String, Integer>>> readAll(@AuthenticationPrincipal AuthUser me) {
		int count = notificationService.markAllRead(me.userId());
		return ResponseEntity.ok(ApiResponse.ok(count + " message(s) marked as read", Map.of("marked", count)));
	}

	@PostMapping("/mine/{id}/read")
	@PreAuthorize("isAuthenticated()")
	@Operation(summary = "Mark one of my messages as read (404 if it is not mine)")
	public ResponseEntity<ApiResponse<Void>> read(@PathVariable long id, @AuthenticationPrincipal AuthUser me) {
		notificationService.markRead(id, me.userId());
		return ResponseEntity.ok(ApiResponse.ok("Marked as read"));
	}

	// -------------------------------------- owner / admin: one notification

	@GetMapping("/{id}")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "One notification with its final text, status and any error")
	public ResponseEntity<ApiResponse<NotificationResponse>> get(@PathVariable long id) {
		return ResponseEntity.ok(ApiResponse.ok(notificationService.get(id)));
	}

	@PostMapping("/{id}/retry")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Put one failed message back in the queue")
	public ResponseEntity<ApiResponse<NotificationResponse>> retry(@PathVariable long id,
			@AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Notification queued again", notificationService.retry(id, actor)));
	}
}
