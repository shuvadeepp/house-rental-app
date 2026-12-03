package tech.csm.exception;

import org.springframework.http.HttpStatus;

/** Rate limit reached (for example too many OTP requests). HTTP 429. */
public class TooManyRequestsException extends AppException {

	private static final long serialVersionUID = 1L;

	public TooManyRequestsException(String message) {
		super(HttpStatus.TOO_MANY_REQUESTS, message);
	}
}
