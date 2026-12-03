package tech.csm.service;

/**
 * Delivers a login OTP to a phone. The current implementation only logs it;
 * a WhatsApp (Meta Cloud API) or SMS implementation will replace it later
 * without touching AuthService.
 */
public interface OtpSender {

	void send(String phone, String otp, int validMinutes);
}
