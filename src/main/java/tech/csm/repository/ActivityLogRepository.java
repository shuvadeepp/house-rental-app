package tech.csm.repository;

import java.sql.Types;
import java.time.LocalDate;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.ActivityLog;
import tech.csm.util.Db;

/** Calls the USP_ACTIVITY_LOG_* stored procedures. */
@Repository
public class ActivityLogRepository {

	private static final RowMapper<ActivityLog> LOG = (rs, i) -> new ActivityLog(
			Db.bigint(rs, "bint_activity_log_id"), Db.integer(rs, "int_user_id"), rs.getString("vch_user_name"),
			rs.getString("vch_action"), rs.getString("vch_ref_type"), Db.integer(rs, "int_ref_id"),
			rs.getString("jsn_before"), rs.getString("jsn_after"), rs.getString("vch_ip"),
			Db.dateTime(rs, "dtm_created_at"));

	private final ProcedureExecutor executor;

	public ActivityLogRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	public PagedRows<ActivityLog> findAll(int page, int size, String search, Integer userId, String refType,
			LocalDate from, LocalDate to) {
		ProcResult result = executor.execute(ProcCall.of("USP_ACTIVITY_LOG_GET_ALL")
				.in("p_page", Types.INTEGER, page).in("p_size", Types.INTEGER, size)
				.in("p_search", Types.VARCHAR, search).in("p_user_id", Types.INTEGER, userId)
				.in("p_ref_type", Types.VARCHAR, refType)
				.in("p_from_date", Types.DATE, from == null ? null : java.sql.Date.valueOf(from))
				.in("p_to_date", Types.DATE, to == null ? null : java.sql.Date.valueOf(to)).totalRowsOut()
				.rows(LOG));
		return new PagedRows<>(result.rows(), result.totalRows());
	}

	/** Writes one audit row. Used by services for actions that have no procedure of their own. */
	public ProcResult insert(Integer userId, String action, String refType, Integer refId, String before,
			String after, String ip) {
		return executor.execute(ProcCall.of("USP_ACTIVITY_LOG_INSERT").in("p_user_id", Types.INTEGER, userId)
				.in("p_action", Types.VARCHAR, action).in("p_ref_type", Types.VARCHAR, refType)
				.in("p_ref_id", Types.INTEGER, refId).in("p_before", Types.VARCHAR, before)
				.in("p_after", Types.VARCHAR, after).in("p_ip", Types.VARCHAR, ip).writeOuts()
				.out(ProcCall.P_NEW_ID, Types.BIGINT));
	}
}
