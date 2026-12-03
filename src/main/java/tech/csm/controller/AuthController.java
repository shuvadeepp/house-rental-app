package tech.csm.controller;

import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthRequests.ChangePasswordRequest;
import tech.csm.dto.AuthRequests.LoginRequest;
import tech.csm.dto.AuthRequests.OtpRequest;
import tech.csm.dto.AuthRequests.OtpVerifyRequest;
import tech.csm.dto.AuthRequests.RefreshRequest;
import tech.csm.dto.AuthResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.UserResponse;
import tech.csm.service.AuthService;
import tech.csm.util.ClientInfo;

@RestController
@RequestMapping("/api/auth")
@Tag(name = "Auth", description = "Login (owner/admin password, tenant OTP), refresh, logout")
public class AuthController {

	private final AuthService authService;

	public AuthController(AuthService authService) {
		this.authService = authService;
	}

	@PostMapping("/login")
	@Operation(summary = "Owner/admin login with phone and password")
	public ResponseEntity<ApiResponse<AuthResponse>> login(@Valid @RequestBody LoginRequest request,
			HttpServletRequest http) {
		AuthResponse response = authService.login(request, ClientInfo.ip(http), ClientInfo.device(http));
		return ResponseEntity.ok(ApiResponse.ok("Login successful", response));
	}

	@PostMapping("/otp/request")
	@Operation(summary = "Tenant login step 1: send an OTP (the same answer is given for unknown phones)")
	public ResponseEntity<ApiResponse<Void>> requestOtp(@Valid @RequestBody OtpRequest request) {
		authService.requestOtp(request);
		return ResponseEntity.ok(ApiResponse.ok("If this number is registered, an OTP has been sent"));
	}

	@PostMapping("/otp/verify")
	@Operation(summary = "Tenant login step 2: verify the OTP")
	public ResponseEntity<ApiResponse<AuthResponse>> verifyOtp(@Valid @RequestBody OtpVerifyRequest request,
			HttpServletRequest http) {
		AuthResponse response = authService.verifyOtp(request, ClientInfo.ip(http), ClientInfo.device(http));
		return ResponseEntity.ok(ApiResponse.ok("Login successful", response));
	}

	@PostMapping("/refresh")
	@Operation(summary = "Exchange a refresh token for a new access token and a new refresh token")
	public ResponseEntity<ApiResponse<AuthResponse>> refresh(@Valid @RequestBody RefreshRequest request,
			HttpServletRequest http) {
		AuthResponse response = authService.refresh(request, ClientInfo.device(http));
		return ResponseEntity.ok(ApiResponse.ok("Token refreshed", response));
	}

	@PostMapping("/logout")
	@Operation(summary = "Revoke the refresh token")
	public ResponseEntity<ApiResponse<Void>> logout(@Valid @RequestBody RefreshRequest request) {
		authService.logout(request);
		return ResponseEntity.ok(ApiResponse.ok("Logged out"));
	}

	@GetMapping("/me")
	@Operation(summary = "The logged-in user")
	public ResponseEntity<ApiResponse<UserResponse>> me(@AuthenticationPrincipal AuthUser caller) {
		return ResponseEntity.ok(ApiResponse.ok(authService.me(caller)));
	}

	@PostMapping("/change-password")
	@Operation(summary = "Owner/admin changes their own password (signs out every device)")
	public ResponseEntity<ApiResponse<Void>> changePassword(@AuthenticationPrincipal AuthUser caller,
			@Valid @RequestBody ChangePasswordRequest request) {
		authService.changePassword(caller, request);
		return ResponseEntity.ok(ApiResponse.ok("Password changed. Please log in again"));
	}
}
