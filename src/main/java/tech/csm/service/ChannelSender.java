package tech.csm.service;

/**
 * Sends one message through one channel (WHATSAPP, SMS, EMAIL, IN_APP). Today every channel has a
 * logging stub. The Meta WhatsApp Cloud API (and an SMS provider) will later be added as classes that
 * implement this interface for their channel, replacing the stub for that channel; nothing else changes.
 */
public interface ChannelSender {

	/** The m_notification_channel code this sender serves. */
	String channel();

	/** True when a phone number is required (WHATSAPP, SMS). */
	boolean needsPhone();

	/**
	 * Delivers the message and returns the provider's message id.
	 *
	 * @throws RuntimeException when the provider refuses; the text becomes the notification's error
	 */
	String send(String phone, String message, String templateCode);
}
