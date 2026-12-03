package tech.csm.service.impl;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

import tech.csm.service.OtpSender;
import tech.csm.util.PhoneUtil;

/** STUB: prints the OTP to the console instead of sending it. Replace with WhatsApp/SMS. */
@Component
public class LoggingOtpSender implements OtpSender {

	private static final Logger log = LoggerFactory.getLogger(LoggingOtpSender.class);

	@Override
	public void send(String phone, String otp, int validMinutes) {
		log.info("[OTP STUB] Login OTP for {} is {} (valid {} minutes). Not sent to any phone.",
				PhoneUtil.mask(phone), otp, validMinutes);
	}
}
