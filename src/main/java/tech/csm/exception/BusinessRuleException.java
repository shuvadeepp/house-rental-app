package tech.csm.exception;

import org.springframework.http.HttpStatus;

/** Procedure status 3: the request is valid but a business rule forbids it. HTTP 409. */
public class BusinessRuleException extends AppException {

	private static final long serialVersionUID = 1L;

	public BusinessRuleException(String message) {
		super(HttpStatus.CONFLICT, message);
	}
}
