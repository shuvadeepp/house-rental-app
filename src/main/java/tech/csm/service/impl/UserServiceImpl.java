package tech.csm.service.impl;

import java.util.List;

import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;

import tech.csm.constants.RoleCode;
import tech.csm.dto.AuthUser;
import tech.csm.dto.PageResponse;
import tech.csm.dto.UserRequests.CreateAdminRequest;
import tech.csm.dto.UserRequests.CreateTenantRequest;
import tech.csm.dto.UserRequests.UpdateUserRequest;
import tech.csm.dto.UserResponse;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.repository.PagedRows;
import tech.csm.repository.UserRepository;
import tech.csm.entity.UserEntity;
import tech.csm.service.UserService;
import tech.csm.util.PhoneUtil;

@Service
public class UserServiceImpl implements UserService {

	private final UserRepository userRepository;
	private final PasswordEncoder passwordEncoder;

	public UserServiceImpl(UserRepository userRepository, PasswordEncoder passwordEncoder) {
		this.userRepository = userRepository;
		this.passwordEncoder = passwordEncoder;
	}

	@Override
	public PageResponse<UserResponse> list(int page, int size, String search, Integer roleId, Boolean active) {
		PagedRows<UserEntity> rows = userRepository.findAll(page, size, blankToNull(search), roleId, active);
		return PageResponse.of(rows.rows().stream().map(UserResponse::from).toList(), page, size, rows.totalRows());
	}

	@Override
	public UserResponse get(int userId) {
		return userRepository.findById(userId).map(UserResponse::from)
				.orElseThrow(() -> new ResourceNotFoundException("User not found"));
	}

	@Override
	public List<UserResponse> dropdown(Integer roleId) {
		return userRepository.findAll(1, 100, null, roleId, true).rows().stream().map(UserResponse::from).toList();
	}

	@Override
	public UserResponse createAdmin(CreateAdminRequest request, AuthUser actor) {
		Integer newId = userRepository.insert(request.name().trim(), blankToNull(request.username()),
				PhoneUtil.normalize(request.phone()), blankToNull(request.email()),
				passwordEncoder.encode(request.password()), RoleCode.ADMIN_ID, request.whatsappOptIn(),
				actor.userId()).orThrow().newId();
		return get(newId);
	}

	@Override
	public UserResponse createTenant(CreateTenantRequest request, AuthUser actor) {
		Integer newId = userRepository.insert(request.name().trim(), blankToNull(request.username()),
				PhoneUtil.normalize(request.phone()), blankToNull(request.email()), null, RoleCode.TENANT_ID,
				request.whatsappOptIn(), actor.userId()).orThrow().newId();
		return get(newId);
	}

	@Override
	public UserResponse update(int userId, UpdateUserRequest request, AuthUser actor) {
		userRepository.update(userId, request.name().trim(), blankToNull(request.username()),
				PhoneUtil.normalize(request.phone()), blankToNull(request.email()), request.whatsappOptIn(),
				actor.userId()).orThrow();
		return get(userId);
	}

	@Override
	public void deactivate(int userId, AuthUser actor) {
		userRepository.delete(userId, actor.userId()).orThrow();
	}

	@Override
	public void restore(int userId, AuthUser actor) {
		userRepository.restore(userId, actor.userId()).orThrow();
	}

	private static String blankToNull(String value) {
		return value == null || value.isBlank() ? null : value.trim();
	}
}
