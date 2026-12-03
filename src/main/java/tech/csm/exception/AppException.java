package tech.csm.exception;

import org.springframework.http.HttpStatus;

/** Base class of every error that maps to a specific HTTP status. */
public abstract class AppException extends RuntimeException {

	private static final long serialVersionUID = 1L;

	private final HttpStatus status;

	protected AppException(HttpStatus status, String message) {
		super(message);
		this.status = status;
	}

	protected AppException(HttpStatus status, String message, Throwable cause) {
		super(message, cause);
		this.status = status;
	}

	public HttpStatus getStatus() {
		return status;
	}
}
