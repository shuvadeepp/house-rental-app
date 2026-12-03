package tech.csm.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

/** Binds app.bootstrap.* : the first OWNER, created once when t_user is empty. */
@ConfigurationProperties(prefix = "app.bootstrap")
public record BootstrapProperties(String ownerName, String ownerUsername, String ownerPhone, String ownerEmail,
		String ownerPassword) {

	public boolean isConfigured() {
		return notBlank(ownerName) && notBlank(ownerPhone) && notBlank(ownerPassword);
	}

	private static boolean notBlank(String value) {
		return value != null && !value.isBlank();
	}
}
