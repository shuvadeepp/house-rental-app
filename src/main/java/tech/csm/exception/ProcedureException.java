package tech.csm.exception;

import org.springframework.http.HttpStatus;

/**
 * Procedure status 9 or a failed database call. HTTP 500. The detail is logged
 * on the server and is never sent to the client.
 */
public class ProcedureException extends AppException {

	private static final long serialVersionUID = 1L;

	public ProcedureException(String message) {
		super(HttpStatus.INTERNAL_SERVER_ERROR, message);
	}

	public ProcedureException(String message, Throwable cause) {
		super(HttpStatus.INTERNAL_SERVER_ERROR, message, cause);
	}
}
