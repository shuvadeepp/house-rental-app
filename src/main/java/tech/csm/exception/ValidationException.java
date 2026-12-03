package tech.csm.exception;

import org.springframework.http.HttpStatus;

/** Procedure status 1: invalid input or duplicate. HTTP 400. */
public class ValidationException extends AppException {

	private static final long serialVersionUID = 1L;

	public ValidationException(String message) {
		super(HttpStatus.BAD_REQUEST, message);
	}
}
