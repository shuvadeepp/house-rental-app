package tech.csm.config;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.Scheduled;

import tech.csm.dto.DailyJobsResponse;
import tech.csm.service.BillService;

/**
 * The nightly job (default 00:05 India time; change app.scheduler.cron, or switch it off with
 * app.scheduler.enabled=false). It bills every tenancy whose billing day has come, marks unpaid bills
 * overdue and queues rent reminders. Running twice, or on two servers, is harmless: it never bills a
 * month twice and sends one reminder per bill.
 */
@Configuration
@ConditionalOnProperty(name = "app.scheduler.enabled", havingValue = "true", matchIfMissing = true)
public class BillScheduler {

	private static final Logger log = LoggerFactory.getLogger(BillScheduler.class);

	private final BillService billService;

	public BillScheduler(BillService billService) {
		this.billService = billService;
	}

	@Scheduled(cron = "${app.scheduler.cron:0 5 0 * * *}", zone = "Asia/Kolkata")
	public void nightly() {
		try {
			DailyJobsResponse r = billService.runDailyJobs();
			log.info("Nightly job {}: {} bill(s) created ({} already billed, {} from advance), {} marked overdue, {} reminder(s) queued",
					r.asOf(), r.billsCreated(), r.billsAlreadyBilled(), r.billsFromAdvance(), r.markedOverdue(),
					r.remindersQueued());
		} catch (RuntimeException ex) {
			// never let a failed night stop the scheduler; the next run catches up
			log.error("Nightly job failed: {}", ex.getMessage(), ex);
		}
	}
}
