package tech.csm.config;

import java.util.List;

import org.springframework.boot.context.properties.ConfigurationProperties;

/** Binds app.cors.* . Several origins may be given comma separated. */
@ConfigurationProperties(prefix = "app.cors")
public record CorsProperties(List<String> allowedOrigins) {
}
