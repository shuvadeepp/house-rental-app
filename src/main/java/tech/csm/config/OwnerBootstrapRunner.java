package tech.csm.config;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Component;

import tech.csm.repository.ProcResult;
import tech.csm.repository.UserRepository;
import tech.csm.util.PhoneUtil;

/**
 * Creates the first OWNER at startup, but only when APP_OWNER_NAME, APP_OWNER_PHONE
 * and APP_OWNER_PASSWORD are set. USP_AUTH_CREATE_OWNER itself refuses to do anything
 * once t_user has any row, so leaving the variables set is harmless.
 */
@Component
public class OwnerBootstrapRunner implements ApplicationRunner {

	private static final Logger log = LoggerFactory.getLogger(OwnerBootstrapRunner.class);

	private final BootstrapProperties properties;
	private final UserRepository userRepository;
	private final PasswordEncoder passwordEncoder;

	public OwnerBootstrapRunner(BootstrapProperties properties, UserRepository userRepository,
			PasswordEncoder passwordEncoder) {
		this.properties = properties;
		this.userRepository = userRepository;
		this.passwordEncoder = passwordEncoder;
	}

	@Override
	public void run(ApplicationArguments args) {
		if (!properties.isConfigured()) {
			log.info("Owner bootstrap skipped (APP_OWNER_NAME / APP_OWNER_PHONE / APP_OWNER_PASSWORD not all set)");
			return;
		}
		try {
			String phone = PhoneUtil.normalize(properties.ownerPhone());
			String email = properties.ownerEmail() == null || properties.ownerEmail().isBlank() ? null
					: properties.ownerEmail().trim();
			String username = properties.ownerUsername() == null || properties.ownerUsername().isBlank() ? null
					: properties.ownerUsername().trim();
			ProcResult result = userRepository.createOwner(properties.ownerName().trim(), username, phone, email,
					passwordEncoder.encode(properties.ownerPassword()));
			if (result.isSuccess()) {
				log.info("Owner account created for phone {}", PhoneUtil.mask(phone));
			} else {
				log.info("Owner bootstrap not applied: {}", result.message());
			}
		} catch (RuntimeException ex) {
			// never stop the application because of the bootstrap (for example procedures not imported yet)
			log.error("Owner bootstrap failed: {}", ex.getMessage());
		}
	}
}
