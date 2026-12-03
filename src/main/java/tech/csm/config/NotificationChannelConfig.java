package tech.csm.config;

import java.util.HashSet;
import java.util.Set;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

import tech.csm.service.ChannelSender;
import tech.csm.service.impl.LoggingChannelSender;

/**
 * One sender per channel. These are logging stubs. To go live with WhatsApp, write a ChannelSender for
 * channel "WHATSAPP" that calls the Meta Cloud API and delete the WHATSAPP bean below.
 */
@Configuration
public class NotificationChannelConfig {

	@Bean
	public ChannelSender whatsappSender(NotificationProperties properties) {
		return new LoggingChannelSender("WHATSAPP", true, failNumbers(properties));
	}

	@Bean
	public ChannelSender smsSender(NotificationProperties properties) {
		return new LoggingChannelSender("SMS", true, failNumbers(properties));
	}

	@Bean
	public ChannelSender emailSender(NotificationProperties properties) {
		return new LoggingChannelSender("EMAIL", false, failNumbers(properties));
	}

	@Bean
	public ChannelSender inAppSender(NotificationProperties properties) {
		return new LoggingChannelSender("IN_APP", false, failNumbers(properties));
	}

	private static Set<String> failNumbers(NotificationProperties properties) {
		return new HashSet<>(properties.stubFailNumbers() == null ? Set.of() : properties.stubFailNumbers());
	}
}
