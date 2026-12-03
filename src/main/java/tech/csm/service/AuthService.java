package tech.csm.service;

import tech.csm.dto.AuthRequests.ChangePasswordRequest;
import tech.csm.dto.AuthRequests.LoginRequest;
import tech.csm.dto.AuthRequests.OtpRequest;
import tech.csm.dto.AuthRequests.OtpVerifyRequest;
import tech.csm.dto.AuthRequests.RefreshRequest;
import tech.csm.dto.AuthResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.UserResponse;

public interface AuthService {

	/** Owner/admin login with phone and password. */
	AuthResponse login(LoginRequest request, String ip, String device);

	/** Tenant step 1: generate, store and "send" an OTP. Always answers the same, to avoid revealing which phones exist. */
	void requestOtp(OtpRequest request);

	/** Tenant step 2: check the OTP and log in. */
	AuthResponse verifyOtp(OtpVerifyRequest request, String ip, String device);

	/** Swap a refresh token for a new access token and a new refresh token. */
	AuthResponse refresh(RefreshRequest request, String device);

	/** Revokes the refresh token. Safe to call twice. */
	void logout(RefreshRequest request);

	UserResponse me(AuthUser caller);

	void changePassword(AuthUser caller, ChangePasswordRequest request);
}
