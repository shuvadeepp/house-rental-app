package tech.csm.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/** Binds app.frontend.* : where the web app lives, used for the links inside messages. */
@ConfigurationProperties(prefix = "app.frontend")
public record FrontendProperties(@DefaultValue("http://localhost:4200") String baseUrl) {
}
