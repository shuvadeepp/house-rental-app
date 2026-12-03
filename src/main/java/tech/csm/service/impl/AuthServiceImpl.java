package tech.csm.service.impl;

import java.util.Optional;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;

import tech.csm.config.OtpProperties;
import tech.csm.constants.ProcStatus;
import tech.csm.constants.RoleCode;
import tech.csm.dto.AuthRequests.ChangePasswordRequest;
import tech.csm.dto.AuthRequests.LoginRequest;
import tech.csm.dto.AuthRequests.OtpRequest;
import tech.csm.dto.AuthRequests.OtpVerifyRequest;
import tech.csm.dto.AuthRequests.RefreshRequest;
import tech.csm.dto.AuthResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.UserResponse;
import tech.csm.entity.OtpRecord;
import tech.csm.entity.UserCredentials;
import tech.csm.entity.UserEntity;
import tech.csm.exception.AuthenticationFailedException;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.exception.TooManyRequestsException;
import tech.csm.repository.AuthTokenRepository;
import tech.csm.repository.ProcResult;
import tech.csm.repository.UserRepository;
import tech.csm.service.AuthService;
import tech.csm.service.OtpSender;
import tech.csm.util.JwtService;
import tech.csm.util.PhoneUtil;
import tech.csm.util.TokenUtil;

@Service
public class AuthServiceImpl implements AuthService {

	private static final Logger log = LoggerFactory.getLogger(AuthServiceImpl.class);

	private static final String OTP_PURPOSE = "LOGIN";
	private static final String BAD_LOGIN = "Invalid phone or password";
	private static final String BAD_OTP = "Invalid or expired OTP";
	private static final String BAD_REFRESH = "Session expired. Please log in again";

	private final UserRepository userRepository;
	private final AuthTokenRepository tokenRepository;
	private final PasswordEncoder passwordEncoder;
	private final JwtService jwtService;
	private final OtpSender otpSender;
	private final OtpProperties otpProperties;
	/** Compared against when the phone is unknown, so response time does not reveal which phones exist. */
	private final String dummyHash;

	public AuthServiceImpl(UserRepository userRepository, AuthTokenRepository tokenRepository,
			PasswordEncoder passwordEncoder, JwtService jwtService, OtpSender otpSender,
			OtpProperties otpProperties) {
		this.userRepository = userRepository;
		this.tokenRepository = tokenRepository;
		this.passwordEncoder = passwordEncoder;
		this.jwtService = jwtService;
		this.otpSender = otpSender;
		this.otpProperties = otpProperties;
		this.dummyHash = passwordEncoder.encode(TokenUtil.newRefreshToken());
	}

	// ------------------------------------------------------------ password login

	@Override
	public AuthResponse login(LoginRequest request, String ip, String device) {
		Optional<UserCredentials> found = userRepository.findCredentials(toLoginKey(request.loginId()));

		String storedHash = found.map(UserCredentials::passwordHash).filter(h -> h != null && !h.isBlank())
				.orElse(dummyHash);
		boolean passwordOk = passwordEncoder.matches(request.password(), storedHash);

		if (found.isEmpty() || !passwordOk || !found.get().active() || !isStaff(found.get().roleCode())) {
			throw new AuthenticationFailedException(BAD_LOGIN);
		}
		return startSession(found.get().id(), ip, device);
	}

	// ----------------------------------------------------------------- tenant OTP

	@Override
	public void requestOtp(OtpRequest request) {
		String phone = PhoneUtil.normalize(request.phone());
		String otp = TokenUtil.newNumericCode(otpProperties.length());

		ProcResult result = tokenRepository.createOtp(phone, passwordEncoder.encode(otp), OTP_PURPOSE,
				otpProperties.validMinutes());

		switch (result.statusCode()) {
		case ProcStatus.SUCCESS -> otpSender.send(phone, otp, otpProperties.validMinutes());
		case ProcStatus.NOT_FOUND -> log.info("OTP requested for an unknown or non-tenant phone {}", PhoneUtil.mask(phone));
		case ProcStatus.BUSINESS_RULE -> throw new TooManyRequestsException(result.message());
		default -> result.orThrow();
		}
	}

	@Override
	public AuthResponse verifyOtp(OtpVerifyRequest request, String ip, String device) {
		String phone = PhoneUtil.normalize(request.phone());

		OtpRecord otp = tokenRepository.findActiveOtp(phone, OTP_PURPOSE)
				.orElseThrow(() -> new AuthenticationFailedException(BAD_OTP));

		if (!passwordEncoder.matches(request.otp(), otp.codeHash())) {
			tokenRepository.registerOtpFailure(otp.id());
			throw new AuthenticationFailedException(BAD_OTP);
		}
		// consume first: a second parallel request with the same code must fail
		ProcResult consumed = tokenRepository.consumeOtp(otp.id());
		if (consumed.statusCode() != ProcStatus.SUCCESS) {
			throw new AuthenticationFailedException(BAD_OTP);
		}

		UserCredentials user = userRepository.findCredentials(phone)
				.filter(u -> u.active() && RoleCode.TENANT.equals(u.roleCode()))
				.orElseThrow(() -> new AuthenticationFailedException(BAD_OTP));
		return startSession(user.id(), ip, device);
	}

	// ------------------------------------------------------------ refresh / logout

	@Override
	public AuthResponse refresh(RefreshRequest request, String device) {
		String newRefreshToken = TokenUtil.newRefreshToken();
		ProcResult rotated = tokenRepository.rotateRefreshToken(TokenUtil.sha256Hex(request.refreshToken()),
				TokenUtil.sha256Hex(newRefreshToken), device, jwtService.refreshTtlDays());

		if (rotated.statusCode() == ProcStatus.NOT_FOUND || rotated.statusCode() == ProcStatus.VALIDATION) {
			throw new AuthenticationFailedException(BAD_REFRESH);
		}
		rotated.orThrow();

		Integer userId = rotated.intOut("p_user_id");
		UserEntity user = userRepository.findById(userId)
				.filter(UserEntity::active)
				.orElseThrow(() -> new AuthenticationFailedException(BAD_REFRESH));
		return buildResponse(user, newRefreshToken);
	}

	@Override
	public void logout(RefreshRequest request) {
		ProcResult result = tokenRepository.revokeRefreshToken(TokenUtil.sha256Hex(request.refreshToken()));
		// an unknown or already revoked token means "already logged out"
		if (result.statusCode() == ProcStatus.ERROR) {
			result.orThrow();
		}
	}

	// -------------------------------------------------------------- profile / password

	@Override
	public UserResponse me(AuthUser caller) {
		return userRepository.findById(caller.userId()).map(UserResponse::from)
				.orElseThrow(() -> new ResourceNotFoundException("User not found"));
	}

	@Override
	public void changePassword(AuthUser caller, ChangePasswordRequest request) {
		UserEntity user = userRepository.findById(caller.userId())
				.orElseThrow(() -> new ResourceNotFoundException("User not found"));
		UserCredentials credentials = userRepository.findCredentials(user.phone())
				.orElseThrow(() -> new ResourceNotFoundException("User not found"));

		boolean currentOk = credentials.passwordHash() != null
				&& passwordEncoder.matches(request.currentPassword(), credentials.passwordHash());
		if (!currentOk) {
			throw new AuthenticationFailedException("Current password is incorrect");
		}
		userRepository.changePassword(caller.userId(), passwordEncoder.encode(request.newPassword()),
				caller.userId()).orThrow();
	}

	// -------------------------------------------------------------------- helpers

	/** A value made only of digits, spaces, + or - is a phone number; anything else is a username. */
	private static String toLoginKey(String loginId) {
		String trimmed = loginId.trim();
		return trimmed.matches("^[0-9+][0-9 +()-]*$") ? PhoneUtil.normalize(trimmed) : trimmed;
	}

	private boolean isStaff(String roleCode) {
		return RoleCode.OWNER.equals(roleCode) || RoleCode.ADMIN.equals(roleCode);
	}

	/** Stores a new refresh token, stamps the login and builds the response. */
	private AuthResponse startSession(int userId, String ip, String device) {
		UserEntity user = userRepository.findById(userId)
				.orElseThrow(() -> new AuthenticationFailedException(BAD_LOGIN));

		String refreshToken = TokenUtil.newRefreshToken();
		tokenRepository.createRefreshToken(userId, TokenUtil.sha256Hex(refreshToken), device,
				jwtService.refreshTtlDays()).orThrow();
		userRepository.recordLogin(userId, ip).orThrow();
		return buildResponse(user, refreshToken);
	}

	private AuthResponse buildResponse(UserEntity user, String refreshToken) {
		String accessToken = jwtService.generateAccessToken(user.id(), user.roleCode(), user.name());
		return new AuthResponse(accessToken, refreshToken, "Bearer", jwtService.accessTtlSeconds(),
				UserResponse.from(user));
	}
}
