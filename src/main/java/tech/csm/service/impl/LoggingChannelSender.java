package tech.csm.service.impl;

import java.util.Set;
import java.util.UUID;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import tech.csm.service.ChannelSender;
import tech.csm.util.PhoneUtil;

/**
 * STUB: writes the message to the log instead of sending it. Numbers listed in
 * app.notifications.stub-fail-numbers make it fail on purpose, so the failure and retry flow can be tested.
 */
public class LoggingChannelSender implements ChannelSender {

	private static final Logger log = LoggerFactory.getLogger(LoggingChannelSender.class);

	private final String channel;
	private final boolean needsPhone;
	private final Set<String> failNumbers;

	public LoggingChannelSender(String channel, boolean needsPhone, Set<String> failNumbers) {
		this.channel = channel;
		this.needsPhone = needsPhone;
		this.failNumbers = failNumbers;
	}

	@Override
	public String channel() {
		return channel;
	}

	@Override
	public boolean needsPhone() {
		return needsPhone;
	}

	@Override
	public String send(String phone, String message, String templateCode) {
		if (phone != null && failNumbers.contains(phone)) {
			throw new IllegalStateException("Stub gateway refused the message for " + PhoneUtil.mask(phone));
		}
		log.info("[{} STUB] to {} ({}): {}", channel, PhoneUtil.mask(phone), templateCode, message);
		return "STUB-" + channel + "-" + UUID.randomUUID();
	}
}
