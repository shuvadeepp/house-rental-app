package tech.csm.config;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.Scheduled;

import tech.csm.service.NotificationService;

/**
 * Sends the queued notifications every 30 seconds (app.notifications.dispatch-delay-ms).
 * Switch off with app.notifications.enabled=false; the owner can still send by hand.
 */
@Configuration
@ConditionalOnProperty(name = "app.notifications.enabled", havingValue = "true", matchIfMissing = true)
public class NotificationScheduler {

	private static final Logger log = LoggerFactory.getLogger(NotificationScheduler.class);

	private final NotificationService notificationService;

	public NotificationScheduler(NotificationService notificationService) {
		this.notificationService = notificationService;
	}

	@Scheduled(fixedDelayString = "${app.notifications.dispatch-delay-ms:30000}", initialDelayString = "${app.notifications.initial-delay-ms:20000}")
	public void dispatch() {
		try {
			notificationService.dispatch();
		} catch (RuntimeException ex) {
			// a bad moment (database down...) must not stop the schedule; the next run tries again
			log.error("Notification dispatch failed: {}", ex.getMessage());
		}
	}
}
