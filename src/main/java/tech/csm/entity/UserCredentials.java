package tech.csm.entity;

/** Login lookup result. The only place a password hash is ever read. */
public record UserCredentials(Integer id, String name, String username, String phone, String email,
		String passwordHash, Integer roleId, String roleCode, boolean whatsappOptIn, boolean active) {
}
