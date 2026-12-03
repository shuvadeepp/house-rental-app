package tech.csm.repository;

import java.sql.Types;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.ContentPageEntity;
import tech.csm.entity.PageAckEntity;
import tech.csm.util.Db;

/** Calls the USP_PAGE_* stored procedures. */
@Repository
public class ContentPageRepository {

	/** The list of current pages: no text. */
	private static final RowMapper<ContentPageEntity> PAGE_LIST = (rs, i) -> new ContentPageEntity(
			Db.integer(rs, "int_page_id"), rs.getString("vch_slug"), rs.getString("vch_title"), null,
			Db.integer(rs, "int_version"), true, Db.flag(rs, "tny_is_published"), null,
			Db.integer(rs, "int_updated_by"), rs.getString("vch_updated_by_name"), Db.dateTime(rs, "dtm_created_at"),
			Db.dateTime(rs, "dtm_updated_at"), Db.dateTime(rs, "dtm_acknowledged_at"), Db.integer(rs, "int_ack_count"));

	/** One version with its text. */
	private static final RowMapper<ContentPageEntity> PAGE = (rs, i) -> {
		String body = rs.getString("txt_body");
		return new ContentPageEntity(Db.integer(rs, "int_page_id"), rs.getString("vch_slug"),
				rs.getString("vch_title"), body, Db.integer(rs, "int_version"), Db.flag(rs, "tny_is_current"),
				Db.flag(rs, "tny_is_published"), body == null ? 0 : body.length(), Db.integer(rs, "int_updated_by"),
				rs.getString("vch_updated_by_name"), Db.dateTime(rs, "dtm_created_at"),
				Db.dateTime(rs, "dtm_updated_at"), Db.dateTime(rs, "dtm_acknowledged_at"),
				Db.integer(rs, "int_ack_count"));
	};

	/** The history of a page: no text, but its length. */
	private static final RowMapper<ContentPageEntity> VERSION = (rs, i) -> new ContentPageEntity(
			Db.integer(rs, "int_page_id"), rs.getString("vch_slug"), rs.getString("vch_title"), null,
			Db.integer(rs, "int_version"), Db.flag(rs, "tny_is_current"), Db.flag(rs, "tny_is_published"),
			Db.integer(rs, "int_body_length"), Db.integer(rs, "int_updated_by"), rs.getString("vch_updated_by_name"),
			Db.dateTime(rs, "dtm_created_at"), null, null, Db.integer(rs, "int_ack_count"));

	private static final RowMapper<PageAckEntity> ACK = (rs, i) -> new PageAckEntity(Db.integer(rs, "int_user_id"),
			rs.getString("vch_name"), rs.getString("vch_phone"), rs.getString("vch_units"),
			Db.dateTime(rs, "dtm_acknowledged_at"));

	private final ProcedureExecutor executor;

	public ContentPageRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	/** onlyPublished true for tenants and the public; userId is the tenant's own id (to learn what they acknowledged). */
	public List<ContentPageEntity> findAll(boolean onlyPublished, Integer userId) {
		return executor.execute(ProcCall.of("USP_PAGE_GET_ALL").in("p_only_published", Types.TINYINT, onlyPublished ? 1 : 0)
				.in("p_user_id", Types.INTEGER, userId).rows(PAGE_LIST)).rows();
	}

	/** version null = the current version. */
	public Optional<ContentPageEntity> findBySlug(String slug, Integer version, boolean onlyPublished, Integer userId) {
		List<ContentPageEntity> rows = executor.execute(ProcCall.of("USP_PAGE_GET_BY_SLUG").in("p_slug", Types.VARCHAR, slug)
				.in("p_version", Types.INTEGER, version).in("p_only_published", Types.TINYINT, onlyPublished ? 1 : 0)
				.in("p_user_id", Types.INTEGER, userId).rows(PAGE)).rows();
		return rows.stream().findFirst();
	}

	public List<ContentPageEntity> findVersions(String slug) {
		return executor.execute(ProcCall.of("USP_PAGE_VERSIONS_GET").in("p_slug", Types.VARCHAR, slug).rows(VERSION))
				.rows();
	}

	public List<PageAckEntity> findAcknowledgements(String slug) {
		return executor.execute(ProcCall.of("USP_PAGE_ACK_STATUS").in("p_slug", Types.VARCHAR, slug).rows(ACK)).rows();
	}

	/** The result carries OUT p_version. */
	public ProcResult save(String slug, String title, String body, boolean published, boolean notify, Integer actorId) {
		return executor.execute(ProcCall.of("USP_PAGE_SAVE").in("p_slug", Types.VARCHAR, slug)
				.in("p_title", Types.VARCHAR, title).in("p_body", Types.LONGVARCHAR, body)
				.in("p_published", Types.TINYINT, published ? 1 : 0).in("p_notify", Types.TINYINT, notify ? 1 : 0)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts().out("p_version", Types.INTEGER));
	}

	public ProcResult acknowledge(String slug, int userId) {
		return executor.execute(ProcCall.of("USP_PAGE_ACKNOWLEDGE").in("p_slug", Types.VARCHAR, slug)
				.in("p_user_id", Types.INTEGER, userId).writeOuts());
	}
}
