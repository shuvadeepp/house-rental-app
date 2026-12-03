package tech.csm.util;

import jakarta.servlet.http.HttpServletRequest;

/** Reads the caller's IP address and device label from a request. */
public final class ClientInfo {

	private ClientInfo() {
	}

	public static String ip(HttpServletRequest request) {
		String forwarded = request.getHeader("X-Forwarded-For");
		if (forwarded != null && !forwarded.isBlank()) {
			return forwarded.split(",")[0].trim();
		}
		return request.getRemoteAddr();
	}

	/** The User-Agent trimmed to the 150 characters t_refresh_token.vch_device can hold. */
	public static String device(HttpServletRequest request) {
		String agent = request.getHeader("User-Agent");
		if (agent == null || agent.isBlank()) {
			return "unknown";
		}
		return agent.length() > 150 ? agent.substring(0, 150) : agent;
	}
}
