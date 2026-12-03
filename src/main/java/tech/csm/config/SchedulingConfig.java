package tech.csm.config;

import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;

/** Turns on @Scheduled for the nightly bill job and the notification dispatcher (each can be switched off by its own property). */
@Configuration
@EnableScheduling
public class SchedulingConfig {
}
