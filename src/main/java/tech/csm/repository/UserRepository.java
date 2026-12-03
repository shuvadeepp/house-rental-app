package tech.csm.repository;

import java.sql.Types;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.UserCredentials;
import tech.csm.entity.UserEntity;
import tech.csm.util.Db;

/** Calls the USP_USER_* and USP_AUTH_* stored procedures. */
@Repository
public class UserRepository {

	private static final RowMapper<UserEntity> USER = (rs, i) -> new UserEntity(Db.integer(rs, "int_user_id"),
			rs.getString("vch_name"), rs.getString("vch_username"), rs.getString("vch_phone"),
			rs.getString("vch_email"), Db.integer(rs, "int_role_id"), rs.getString("vch_role_code"),
			rs.getString("vch_role_name"), Db.flag(rs, "tny_whatsapp_opt_in"), Db.flag(rs, "tny_is_active"),
			Db.dateTime(rs, "dtm_last_login_at"), Db.dateTime(rs, "dtm_created_at"),
			Db.dateTime(rs, "dtm_updated_at"));

	private static final RowMapper<UserCredentials> CREDENTIALS = (rs, i) -> new UserCredentials(
			Db.integer(rs, "int_user_id"), rs.getString("vch_name"), rs.getString("vch_username"),
			rs.getString("vch_phone"), rs.getString("vch_email"), rs.getString("vch_password_hash"),
			Db.integer(rs, "int_role_id"), rs.getString("vch_role_code"), Db.flag(rs, "tny_whatsapp_opt_in"),
			Db.flag(rs, "tny_is_active"));

	private final ProcedureExecutor executor;

	public UserRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	/** {@code login} is either a canonical phone number or a username. */
	public Optional<UserCredentials> findCredentials(String login) {
		List<UserCredentials> rows = executor.execute(ProcCall.of("USP_AUTH_GET_CREDENTIALS")
				.in("p_login", Types.VARCHAR, login).rows(CREDENTIALS)).rows();
		return rows.stream().findFirst();
	}

	public Optional<UserEntity> findById(int userId) {
		List<UserEntity> rows = executor
				.execute(ProcCall.of("USP_USER_GET_BY_ID").in("p_user_id", Types.INTEGER, userId).rows(USER)).rows();
		return rows.stream().findFirst();
	}

	public PagedRows<UserEntity> findAll(int page, int size, String search, Integer roleId, Boolean active) {
		ProcResult result = executor.execute(ProcCall.of("USP_USER_GET_ALL").in("p_page", Types.INTEGER, page)
				.in("p_size", Types.INTEGER, size).in("p_search", Types.VARCHAR, search)
				.in("p_role_id", Types.INTEGER, roleId).in("p_is_active", Types.TINYINT, Db.bit(active))
				.totalRowsOut().rows(USER));
		return new PagedRows<>(result.rows(), result.totalRows());
	}

	public ProcResult insert(String name, String username, String phone, String email, String passwordHash,
			int roleId, Boolean whatsappOptIn, Integer actorId) {
		return executor.execute(ProcCall.of("USP_USER_INSERT").in("p_name", Types.VARCHAR, name)
				.in("p_username", Types.VARCHAR, username).in("p_phone", Types.VARCHAR, phone)
				.in("p_email", Types.VARCHAR, email).in("p_password_hash", Types.VARCHAR, passwordHash)
				.in("p_role_id", Types.INTEGER, roleId)
				.in("p_whatsapp_opt_in", Types.TINYINT, Db.bit(whatsappOptIn))
				.in("p_actor_id", Types.INTEGER, actorId).insertOuts());
	}

	public ProcResult update(int userId, String name, String username, String phone, String email,
			Boolean whatsappOptIn, Integer actorId) {
		return executor.execute(ProcCall.of("USP_USER_UPDATE").in("p_user_id", Types.INTEGER, userId)
				.in("p_name", Types.VARCHAR, name).in("p_username", Types.VARCHAR, username)
				.in("p_phone", Types.VARCHAR, phone).in("p_email", Types.VARCHAR, email)
				.in("p_whatsapp_opt_in", Types.TINYINT, Db.bit(whatsappOptIn))
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult delete(int userId, Integer actorId) {
		return executor.execute(ProcCall.of("USP_USER_DELETE").in("p_user_id", Types.INTEGER, userId)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult restore(int userId, Integer actorId) {
		return executor.execute(ProcCall.of("USP_USER_RESTORE").in("p_user_id", Types.INTEGER, userId)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult changePassword(int userId, String passwordHash, Integer actorId) {
		return executor.execute(ProcCall.of("USP_USER_CHANGE_PASSWORD").in("p_user_id", Types.INTEGER, userId)
				.in("p_password_hash", Types.VARCHAR, passwordHash).in("p_actor_id", Types.INTEGER, actorId)
				.writeOuts());
	}

	public ProcResult recordLogin(int userId, String ip) {
		return executor.execute(ProcCall.of("USP_USER_RECORD_LOGIN").in("p_user_id", Types.INTEGER, userId)
				.in("p_ip", Types.VARCHAR, ip).writeOuts());
	}

	public ProcResult createOwner(String name, String username, String phone, String email, String passwordHash) {
		return executor.execute(ProcCall.of("USP_AUTH_CREATE_OWNER").in("p_name", Types.VARCHAR, name)
				.in("p_username", Types.VARCHAR, username).in("p_phone", Types.VARCHAR, phone)
				.in("p_email", Types.VARCHAR, email).in("p_password_hash", Types.VARCHAR, passwordHash)
				.insertOuts());
	}
}
