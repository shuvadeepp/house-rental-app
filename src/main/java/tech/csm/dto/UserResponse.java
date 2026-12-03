package tech.csm.dto;

import java.time.LocalDateTime;

import tech.csm.entity.UserEntity;

/** A user as the API shows it. Never carries a password hash. */
public record UserResponse(Integer id, String name, String username, String phone, String email, Integer roleId,
		String role, String roleName, boolean whatsappOptIn, boolean active, LocalDateTime lastLoginAt,
		LocalDateTime createdAt, LocalDateTime updatedAt) {

	public static UserResponse from(UserEntity u) {
		return new UserResponse(u.id(), u.name(), u.username(), u.phone(), u.email(), u.roleId(), u.roleCode(),
				u.roleName(), u.whatsappOptIn(), u.active(), u.lastLoginAt(), u.createdAt(), u.updatedAt());
	}
}
