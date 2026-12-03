package tech.csm.controller;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.PageResponse;
import tech.csm.dto.UserRequests.CreateAdminRequest;
import tech.csm.dto.UserRequests.CreateTenantRequest;
import tech.csm.dto.UserRequests.UpdateUserRequest;
import tech.csm.dto.UserResponse;
import tech.csm.service.UserService;

@RestController
@RequestMapping("/api/users")
@Tag(name = "Users", description = "Owner and admin accounts; tenants are created when an application is approved")
public class UserController {

	private final UserService userService;

	public UserController(UserService userService) {
		this.userService = userService;
	}

	@GetMapping
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "List users (paged, searchable by name/phone/email)")
	public ResponseEntity<ApiResponse<PageResponse<UserResponse>>> list(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "10") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(required = false) String search, @RequestParam(required = false) Integer roleId,
			@RequestParam(required = false) Boolean active) {
		return ResponseEntity.ok(ApiResponse.ok(userService.list(page, size, search, roleId, active)));
	}

	@GetMapping("/dropdown")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Active users for a dropdown, optionally of one role")
	public ResponseEntity<ApiResponse<java.util.List<UserResponse>>> dropdown(
			@RequestParam(required = false) Integer roleId) {
		return ResponseEntity.ok(ApiResponse.ok(userService.dropdown(roleId)));
	}

	@GetMapping("/{id}")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "One user")
	public ResponseEntity<ApiResponse<UserResponse>> get(@PathVariable int id) {
		return ResponseEntity.ok(ApiResponse.ok(userService.get(id)));
	}

	@PostMapping("/admins")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Owner creates an admin")
	public ResponseEntity<ApiResponse<UserResponse>> createAdmin(@Valid @RequestBody CreateAdminRequest request,
			@AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.status(HttpStatus.CREATED)
				.body(ApiResponse.ok("Admin created", userService.createAdmin(request, actor)));
	}

	@PostMapping("/tenants")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Create a tenant login (OTP sign-in, no password). Tenancies come from approved applications.")
	public ResponseEntity<ApiResponse<UserResponse>> createTenant(@Valid @RequestBody CreateTenantRequest request,
			@AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.status(HttpStatus.CREATED)
				.body(ApiResponse.ok("Tenant created", userService.createTenant(request, actor)));
	}

	@PutMapping("/{id}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Owner edits a user's name, username, phone, email or WhatsApp opt-in")
	public ResponseEntity<ApiResponse<UserResponse>> update(@PathVariable int id,
			@Valid @RequestBody UpdateUserRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("User updated", userService.update(id, request, actor)));
	}

	@DeleteMapping("/{id}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Soft delete: deactivate a user and sign them out")
	public ResponseEntity<ApiResponse<Void>> deactivate(@PathVariable int id,
			@AuthenticationPrincipal AuthUser actor) {
		userService.deactivate(id, actor);
		return ResponseEntity.ok(ApiResponse.ok("User deactivated"));
	}

	@PostMapping("/{id}/restore")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Re-activate a deactivated user")
	public ResponseEntity<ApiResponse<Void>> restore(@PathVariable int id, @AuthenticationPrincipal AuthUser actor) {
		userService.restore(id, actor);
		return ResponseEntity.ok(ApiResponse.ok("User restored"));
	}
}
