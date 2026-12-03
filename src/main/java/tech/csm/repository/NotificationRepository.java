package tech.csm.repository;

import java.sql.Types;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.NotificationEntity;
import tech.csm.entity.NotificationSummaryEntity;
import tech.csm.util.Db;

/** Calls the USP_NOTIFICATION_* stored procedures. */
@Repository
public class NotificationRepository {

	private static final RowMapper<NotificationEntity> NOTIFICATION = (rs, i) -> new NotificationEntity(
			Db.bigint(rs, "bint_notification_id"), Db.integer(rs, "int_user_id"), rs.getString("vch_user_name"),
			rs.getString("vch_phone"), rs.getString("vch_template_code"), rs.getString("txt_body"),
			rs.getString("jsn_variables"), rs.getString("jsn_payload"), Db.integer(rs, "int_notification_channel_id"),
			rs.getString("vch_channel_code"), rs.getString("vch_ref_type"), Db.integer(rs, "int_ref_id"),
			Db.integer(rs, "int_status_id"), rs.getString("vch_status_code"), rs.getString("vch_status_name"),
			rs.getString("vch_provider_message_id"), rs.getString("txt_error"), Db.dateTime(rs, "dtm_sent_at"),
			Db.dateTime(rs, "dtm_created_at"), Db.flag(rs, "tny_opt_in"));

	private static final RowMapper<NotificationSummaryEntity> SUMMARY = (rs, i) -> new NotificationSummaryEntity(
			rs.getLong("int_total"), rs.getLong("int_queued"), rs.getLong("int_sent"), rs.getLong("int_delivered"),
			rs.getLong("int_read"), rs.getLong("int_failed"));

	private final ProcedureExecutor executor;

	public NotificationRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	public PagedRows<NotificationEntity> findAll(int page, int size, String search, Integer statusId,
			Integer channelId, String templateCode, Integer userId, String refType, LocalDate from, LocalDate to) {
		ProcResult result = executor.execute(ProcCall.of("USP_NOTIFICATION_GET_ALL")
				.in("p_page", Types.INTEGER, page).in("p_size", Types.INTEGER, size)
				.in("p_search", Types.VARCHAR, search).in("p_status_id", Types.INTEGER, statusId)
				.in("p_channel_id", Types.INTEGER, channelId).in("p_template_code", Types.VARCHAR, templateCode)
				.in("p_user_id", Types.INTEGER, userId).in("p_ref_type", Types.VARCHAR, refType)
				.in("p_from_date", Types.DATE, from == null ? null : java.sql.Date.valueOf(from))
				.in("p_to_date", Types.DATE, to == null ? null : java.sql.Date.valueOf(to)).totalRowsOut()
				.rows(NOTIFICATION));
		return new PagedRows<>(result.rows(), result.totalRows());
	}

	public Optional<NotificationEntity> findById(long id) {
		List<NotificationEntity> rows = executor.execute(
				ProcCall.of("USP_NOTIFICATION_GET_BY_ID").in("p_id", Types.BIGINT, id).rows(NOTIFICATION)).rows();
		return rows.stream().findFirst();
	}

	/** The result carries OUT p_total_rows and p_unread. */
	public ProcResult findMine(int userId, int page, int size, boolean unreadOnly) {
		return executor.execute(ProcCall.of("USP_NOTIFICATION_GET_MINE").in("p_user_id", Types.INTEGER, userId)
				.in("p_page", Types.INTEGER, page).in("p_size", Types.INTEGER, size)
				.in("p_unread_only", Types.TINYINT, Db.bit(unreadOnly)).totalRowsOut()
				.out("p_unread", Types.INTEGER).rows(NOTIFICATION));
	}

	public NotificationSummaryEntity summary() {
		return executor.execute(ProcCall.of("USP_NOTIFICATION_SUMMARY").rows(SUMMARY)).<NotificationSummaryEntity>rows()
				.get(0);
	}

	/** Takes up to {@code limit} queued messages for sending. Rows are in the result. */
	public ProcResult claim(int limit) {
		return executor.execute(ProcCall.of("USP_NOTIFICATION_CLAIM").in("p_limit", Types.INTEGER, limit)
				.writeOuts().out("p_token", Types.VARCHAR).rows(NOTIFICATION));
	}

	public ProcResult markSent(long id, String providerMessageId) {
		return executor.execute(ProcCall.of("USP_NOTIFICATION_MARK_SENT").in("p_id", Types.BIGINT, id)
				.in("p_provider_message_id", Types.VARCHAR, providerMessageId).writeOuts());
	}

	public ProcResult markFailed(long id, String error) {
		return executor.execute(ProcCall.of("USP_NOTIFICATION_MARK_FAILED").in("p_id", Types.BIGINT, id)
				.in("p_error", Types.VARCHAR, error).writeOuts());
	}

	public ProcResult retry(long id, Integer actorId) {
		return executor.execute(ProcCall.of("USP_NOTIFICATION_RETRY").in("p_id", Types.BIGINT, id)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	/** The result carries OUT p_count. */
	public ProcResult retryFailed(Integer actorId) {
		return executor.execute(ProcCall.of("USP_NOTIFICATION_RETRY_FAILED").in("p_actor_id", Types.INTEGER, actorId)
				.writeOuts().out("p_count", Types.INTEGER));
	}

	public ProcResult markRead(long id, int userId) {
		return executor.execute(ProcCall.of("USP_NOTIFICATION_MARK_READ").in("p_id", Types.BIGINT, id)
				.in("p_user_id", Types.INTEGER, userId).writeOuts());
	}

	/** The result carries OUT p_count. */
	public ProcResult markAllRead(int userId) {
		return executor.execute(ProcCall.of("USP_NOTIFICATION_MARK_ALL_READ").in("p_user_id", Types.INTEGER, userId)
				.writeOuts().out("p_count", Types.INTEGER));
	}
}
