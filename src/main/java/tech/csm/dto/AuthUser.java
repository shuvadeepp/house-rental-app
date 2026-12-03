package tech.csm.dto;

/** The authenticated caller, rebuilt from the JWT on every request. */
public record AuthUser(Integer userId, String role, String name) {

	public boolean isOwner() {
		return "OWNER".equals(role);
	}

	public boolean isAdmin() {
		return "ADMIN".equals(role);
	}

	public boolean isTenant() {
		return "TENANT".equals(role);
	}
}
