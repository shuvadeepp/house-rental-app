package tech.csm.config;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.Scheduled;

import tech.csm.dto.EndTenanciesResponse;
import tech.csm.service.TenancyService;

/**
 * Every night (same time as the bill job: app.scheduler.cron, switched off with app.scheduler.enabled=false) it
 * ends the tenancies whose move-out date was yesterday or earlier and frees their units. Running twice is harmless.
 */
@Configuration
@ConditionalOnProperty(name = "app.scheduler.enabled", havingValue = "true", matchIfMissing = true)
public class TenancyScheduler {

	private static final Logger log = LoggerFactory.getLogger(TenancyScheduler.class);

	private final TenancyService tenancyService;

	public TenancyScheduler(TenancyService tenancyService) {
		this.tenancyService = tenancyService;
	}

	@Scheduled(cron = "${app.scheduler.cron:0 5 0 * * *}", zone = "Asia/Kolkata")
	public void endFinishedTenancies() {
		try {
			EndTenanciesResponse r = tenancyService.endDueTenancies();
			log.info("Tenancy job (move-out on or before {}): {} tenancy(ies) ended", r.cutoff(), r.ended());
		} catch (RuntimeException ex) {
			// never let a failed night stop the scheduler; the next run catches up
			log.error("Tenancy job failed: {}", ex.getMessage(), ex);
		}
	}
}
