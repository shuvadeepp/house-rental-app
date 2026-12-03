package tech.csm.config;

import java.util.List;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * Binds app.notifications.*
 * enabled        - switches the automatic dispatcher on/off (the owner can still dispatch by hand)
 * batchSize      - messages taken from the queue per run
 * stubFailNumbers - phone numbers the logging stub should pretend to fail for (testing only; empty = none)
 */
@ConfigurationProperties(prefix = "app.notifications")
public record NotificationProperties(@DefaultValue("true") boolean enabled, @DefaultValue("50") int batchSize,
		@DefaultValue List<String> stubFailNumbers) {
}
