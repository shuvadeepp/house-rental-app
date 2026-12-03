package tech.csm.service;

import java.util.List;

import tech.csm.dto.AuthUser;
import tech.csm.dto.PageResponse;
import tech.csm.dto.UserRequests.CreateAdminRequest;
import tech.csm.dto.UserRequests.CreateTenantRequest;
import tech.csm.dto.UserRequests.UpdateUserRequest;
import tech.csm.dto.UserResponse;

public interface UserService {

	PageResponse<UserResponse> list(int page, int size, String search, Integer roleId, Boolean active);

	UserResponse get(int userId);

	List<UserResponse> dropdown(Integer roleId);

	UserResponse createAdmin(CreateAdminRequest request, AuthUser actor);

	/** A tenant login without a tenancy. Tenancies are created when an application is approved. */
	UserResponse createTenant(CreateTenantRequest request, AuthUser actor);

	UserResponse update(int userId, UpdateUserRequest request, AuthUser actor);

	/** Soft delete: the user is deactivated and signed out everywhere. */
	void deactivate(int userId, AuthUser actor);

	void restore(int userId, AuthUser actor);
}
