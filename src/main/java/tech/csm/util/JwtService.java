package tech.csm.util;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Date;
import java.util.Optional;

import javax.crypto.SecretKey;

import org.springframework.stereotype.Component;

import io.jsonwebtoken.Claims;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import tech.csm.config.JwtProperties;
import tech.csm.dto.AuthUser;

/** Creates and verifies the short-lived access tokens. */
@Component
public class JwtService {

	private static final String CLAIM_ROLE = "role";
	private static final String CLAIM_NAME = "name";

	private final JwtProperties properties;
	private final SecretKey key;

	public JwtService(JwtProperties properties) {
		String secret = properties.secret();
		if (secret == null || secret.getBytes(StandardCharsets.UTF_8).length < 32) {
			throw new IllegalStateException(
					"JWT secret is missing or too short. Set the JWT_SECRET environment variable (or app.jwt.secret "
							+ "in application-local.properties) to at least 32 characters.");
		}
		this.properties = properties;
		this.key = Keys.hmacShaKeyFor(secret.getBytes(StandardCharsets.UTF_8));
	}

	public String generateAccessToken(int userId, String role, String name) {
		Instant now = Instant.now();
		return Jwts.builder().issuer(properties.issuer()).subject(String.valueOf(userId)).claim(CLAIM_ROLE, role)
				.claim(CLAIM_NAME, name).issuedAt(Date.from(now))
				.expiration(Date.from(now.plus(properties.accessExpiryMinutes(), ChronoUnit.MINUTES))).signWith(key)
				.compact();
	}

	/** Returns the caller if the token is genuine and unexpired, otherwise empty. */
	public Optional<AuthUser> parse(String token) {
		try {
			Claims claims = Jwts.parser().verifyWith(key).requireIssuer(properties.issuer()).build()
					.parseSignedClaims(token).getPayload();
			return Optional.of(new AuthUser(Integer.valueOf(claims.getSubject()),
					claims.get(CLAIM_ROLE, String.class), claims.get(CLAIM_NAME, String.class)));
		} catch (JwtException | IllegalArgumentException ex) {
			return Optional.empty();
		}
	}

	public long accessTtlSeconds() {
		return properties.accessExpiryMinutes() * 60L;
	}

	public int refreshTtlDays() {
		return properties.refreshExpiryDays();
	}
}
