package tech.csm.entity;

import java.time.LocalDateTime;

/** A t_user row WITHOUT the password hash. */
public record UserEntity(Integer id, String name, String username, String phone, String email, Integer roleId,
		String roleCode, String roleName, boolean whatsappOptIn, boolean active, LocalDateTime lastLoginAt,
		LocalDateTime createdAt, LocalDateTime updatedAt) {
}
