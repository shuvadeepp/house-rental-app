package tech.csm.repository;

import java.sql.Types;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.OtpRecord;
import tech.csm.util.Db;

/** Calls the USP_OTP_* and USP_REFRESH_TOKEN_* stored procedures. */
@Repository
public class AuthTokenRepository {

	private static final RowMapper<OtpRecord> OTP = (rs, i) -> new OtpRecord(Db.integer(rs, "int_otp_id"),
			rs.getString("vch_code_hash"), rs.getInt("int_attempts"));

	private final ProcedureExecutor executor;

	public AuthTokenRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	// ---------------------------------------------------------------- OTP

	public ProcResult createOtp(String phone, String codeHash, String purpose, int validMinutes) {
		return executor.execute(ProcCall.of("USP_OTP_CREATE").in("p_phone", Types.VARCHAR, phone)
				.in("p_code_hash", Types.VARCHAR, codeHash).in("p_purpose", Types.VARCHAR, purpose)
				.in("p_valid_minutes", Types.INTEGER, validMinutes).insertOuts());
	}

	public Optional<OtpRecord> findActiveOtp(String phone, String purpose) {
		List<OtpRecord> rows = executor.execute(ProcCall.of("USP_OTP_GET_ACTIVE")
				.in("p_phone", Types.VARCHAR, phone).in("p_purpose", Types.VARCHAR, purpose).rows(OTP)).rows();
		return rows.stream().findFirst();
	}

	public ProcResult registerOtpFailure(int otpId) {
		return executor.execute(
				ProcCall.of("USP_OTP_REGISTER_FAILURE").in("p_otp_id", Types.INTEGER, otpId).writeOuts());
	}

	public ProcResult consumeOtp(int otpId) {
		return executor.execute(ProcCall.of("USP_OTP_CONSUME").in("p_otp_id", Types.INTEGER, otpId).writeOuts());
	}

	// ------------------------------------------------------ refresh tokens

	public ProcResult createRefreshToken(int userId, String tokenHash, String device, int validDays) {
		return executor.execute(ProcCall.of("USP_REFRESH_TOKEN_CREATE").in("p_user_id", Types.INTEGER, userId)
				.in("p_token_hash", Types.VARCHAR, tokenHash).in("p_device", Types.VARCHAR, device)
				.in("p_valid_days", Types.INTEGER, validDays).insertOuts());
	}

	/** Revokes the old token and stores the new one; the result carries OUT p_user_id. */
	public ProcResult rotateRefreshToken(String oldHash, String newHash, String device, int validDays) {
		return executor.execute(ProcCall.of("USP_REFRESH_TOKEN_ROTATE").in("p_old_hash", Types.VARCHAR, oldHash)
				.in("p_new_hash", Types.VARCHAR, newHash).in("p_device", Types.VARCHAR, device)
				.in("p_valid_days", Types.INTEGER, validDays).insertOuts().out("p_user_id", Types.INTEGER));
	}

	public ProcResult revokeRefreshToken(String tokenHash) {
		return executor.execute(
				ProcCall.of("USP_REFRESH_TOKEN_REVOKE").in("p_token_hash", Types.VARCHAR, tokenHash).writeOuts());
	}

	public ProcResult revokeAllRefreshTokens(int userId) {
		return executor.execute(
				ProcCall.of("USP_REFRESH_TOKEN_REVOKE_ALL").in("p_user_id", Types.INTEGER, userId).writeOuts());
	}
}
