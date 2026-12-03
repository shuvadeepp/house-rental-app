package tech.csm.controller;

import org.springframework.boot.webmvc.error.ErrorController;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Hidden;
import jakarta.servlet.RequestDispatcher;
import jakarta.servlet.http.HttpServletRequest;
import tech.csm.dto.ApiResponse;

/**
 * Container-level errors (for example a URL the security firewall rejects, such as one
 * containing ";" or an encoded slash) never reach a controller. They are forwarded to
 * /error, and this controller turns them into the same ApiResponse envelope as every
 * other error. The text is generic on purpose: nothing about the request is echoed back.
 */
@Hidden
@RestController
public class ApiErrorController implements ErrorController {

	@RequestMapping("/error")
	public ResponseEntity<ApiResponse<Void>> handleError(HttpServletRequest request) {
		Object code = request.getAttribute(RequestDispatcher.ERROR_STATUS_CODE);
		HttpStatus status = code instanceof Integer value && HttpStatus.resolve(value) != null
				? HttpStatus.resolve(value)
				: HttpStatus.INTERNAL_SERVER_ERROR;
		return ResponseEntity.status(status).body(ApiResponse.error(messageFor(status)));
	}

	private static String messageFor(HttpStatus status) {
		return switch (status) {
		case BAD_REQUEST -> "The request is not valid";
		case UNAUTHORIZED -> "Authentication is required. Please log in.";
		case FORBIDDEN -> "You do not have permission to do this";
		case NOT_FOUND -> "Resource not found";
		case METHOD_NOT_ALLOWED -> "Method is not allowed here";
		case PAYLOAD_TOO_LARGE -> "The request is too large";
		case UNSUPPORTED_MEDIA_TYPE -> "Content type is not supported";
		default -> status.is5xxServerError() ? "Something went wrong on the server. Please try again later."
				: "The request could not be processed";
		};
	}
}
