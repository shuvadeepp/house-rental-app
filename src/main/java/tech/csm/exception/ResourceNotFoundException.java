package tech.csm.exception;

import org.springframework.http.HttpStatus;

/** Procedure status 2: record not found. HTTP 404. */
public class ResourceNotFoundException extends AppException {

	private static final long serialVersionUID = 1L;

	public ResourceNotFoundException(String message) {
		super(HttpStatus.NOT_FOUND, message);
	}
}
