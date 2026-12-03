package tech.csm.dto;

import java.time.OffsetDateTime;

/** The single response envelope used by every endpoint. */
public record ApiResponse<T>(boolean success, String message, T data, OffsetDateTime timestamp) {

	public static <T> ApiResponse<T> ok(String message, T data) {
		return new ApiResponse<>(true, message, data, OffsetDateTime.now());
	}

	public static <T> ApiResponse<T> ok(T data) {
		return ok("Success", data);
	}

	public static ApiResponse<Void> ok(String message) {
		return new ApiResponse<>(true, message, null, OffsetDateTime.now());
	}

	public static <T> ApiResponse<T> error(String message, T data) {
		return new ApiResponse<>(false, message, data, OffsetDateTime.now());
	}

	public static ApiResponse<Void> error(String message) {
		return new ApiResponse<>(false, message, null, OffsetDateTime.now());
	}
}
