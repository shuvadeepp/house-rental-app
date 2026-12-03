package tech.csm.exception;

import org.springframework.http.HttpStatus;

/** Bad credentials, OTP or refresh token. HTTP 401. */
public class AuthenticationFailedException extends AppException {

	private static final long serialVersionUID = 1L;

	public AuthenticationFailedException(String message) {
		super(HttpStatus.UNAUTHORIZED, message);
	}
}
