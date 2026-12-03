package tech.csm;

import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;

/** Needs the MySQL/MariaDB server from application.properties to be running. */
@SpringBootTest(properties = "app.jwt.secret=unit-test-secret-unit-test-secret-0123456789")
class BackendApplicationTests {

	@Test
	void contextLoads() {
	}

}
