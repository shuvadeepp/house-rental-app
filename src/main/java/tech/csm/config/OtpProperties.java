package tech.csm.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

/** Binds app.otp.* . */
@ConfigurationProperties(prefix = "app.otp")
public record OtpProperties(int validMinutes, int length) {
}
