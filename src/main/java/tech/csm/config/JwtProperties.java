package tech.csm.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

/** Binds app.jwt.* . The secret has no default and must come from the environment. */
@ConfigurationProperties(prefix = "app.jwt")
public record JwtProperties(String secret, int accessExpiryMinutes, int refreshExpiryDays, String issuer) {
}
