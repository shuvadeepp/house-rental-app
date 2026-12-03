package tech.csm.repository;

import java.math.BigDecimal;
import java.sql.Types;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.DamageEntity;
import tech.csm.entity.DamageLogEntity;
import tech.csm.entity.DamagePhotoEntity;
import tech.csm.util.Db;

/** Calls the USP_DAMAGE_* stored procedures. */
@Repository
public class DamageRepository {

	private static final RowMapper<DamageEntity> DAMAGE = (rs, i) -> new DamageEntity(
			Db.integer(rs, "int_damage_request_id"), rs.getString("vch_request_no"), Db.integer(rs, "int_tenancy_id"),
			Db.integer(rs, "int_unit_id"), rs.getString("vch_unit_code"), rs.getString("vch_unit_name"),
			Db.integer(rs, "int_user_id"), rs.getString("vch_tenant_name"), rs.getString("vch_tenant_phone"),
			Db.integer(rs, "int_damage_category_id"), rs.getString("vch_category_code"),
			rs.getString("vch_category_name"), rs.getString("vch_title"), rs.getString("txt_description"),
			Db.integer(rs, "int_damage_severity_id"), rs.getString("vch_severity_code"),
			rs.getString("vch_severity_name"), Db.integer(rs, "int_cost_bearer_id"), rs.getString("vch_bearer_code"),
			rs.getString("vch_bearer_name"), Db.decimal(rs, "dec_estimated_amount"),
			Db.decimal(rs, "dec_tenant_share_amount"), Db.decimal(rs, "dec_tenant_share_percent"),
			Db.decimal(rs, "dec_owner_share_amount"), rs.getString("txt_owner_note"), Db.integer(rs, "int_status_id"),
			rs.getString("vch_status_code"), rs.getString("vch_status_name"), Db.integer(rs, "int_decided_by"),
			rs.getString("vch_decided_by_name"), Db.dateTime(rs, "dtm_decided_at"), Db.dateTime(rs, "dtm_resolved_at"),
			Db.integer(rs, "int_bill_id"), rs.getString("vch_bill_no"), rs.getString("vch_bill_status_code"),
			Db.decimal(rs, "dec_bill_outstanding"), Db.integer(rs, "int_photo_count"), Db.flag(rs, "tny_bill_pending"),
			Db.dateTime(rs, "dtm_created_at"), Db.dateTime(rs, "dtm_updated_at"));

	private static final RowMapper<DamageLogEntity> LOG = (rs, i) -> new DamageLogEntity(
			Db.integer(rs, "int_damage_status_log_id"), rs.getString("vch_from_code"), rs.getString("vch_from_name"),
			rs.getString("vch_to_code"), rs.getString("vch_to_name"), rs.getString("txt_comment"),
			Db.integer(rs, "int_changed_by"), rs.getString("vch_changed_by_name"), Db.dateTime(rs, "dtm_created_at"));

	private static final RowMapper<DamagePhotoEntity> PHOTO = (rs, i) -> new DamagePhotoEntity(
			Db.integer(rs, "int_damage_photo_id"), Db.integer(rs, "int_damage_request_id"), rs.getString("vch_stage"),
			Db.integer(rs, "int_uploaded_by"), rs.getString("vch_uploaded_by_name"), null,
			Db.dateTime(rs, "dtm_created_at"));

	private static final RowMapper<DamagePhotoEntity> PHOTO_FILE = (rs, i) -> new DamagePhotoEntity(
			Db.integer(rs, "int_damage_photo_id"), Db.integer(rs, "int_damage_request_id"), rs.getString("vch_stage"),
			null, null, rs.getString("vch_file_path"), null);

	private final ProcedureExecutor executor;

	public DamageRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	// --------------------------------------------------------------------- read

	/** Owner/admin pass userId = null; a tenant passes their own user id and only sees their own requests. */
	public PagedRows<DamageEntity> findAll(int page, int size, String search, String status, String severity,
			Integer categoryId, Integer tenancyId, Integer unitId, Integer userId) {
		ProcResult result = executor.execute(ProcCall.of("USP_DAMAGE_GET_ALL").in("p_page", Types.INTEGER, page)
				.in("p_size", Types.INTEGER, size).in("p_search", Types.VARCHAR, search)
				.in("p_status", Types.VARCHAR, status).in("p_severity", Types.VARCHAR, severity)
				.in("p_category_id", Types.INTEGER, categoryId).in("p_tenancy_id", Types.INTEGER, tenancyId)
				.in("p_unit_id", Types.INTEGER, unitId).in("p_user_id", Types.INTEGER, userId).totalRowsOut()
				.rows(DAMAGE));
		return new PagedRows<>(result.rows(), result.totalRows());
	}

	public Optional<DamageEntity> findById(int requestId, Integer userId) {
		List<DamageEntity> rows = executor.execute(ProcCall.of("USP_DAMAGE_GET_BY_ID")
				.in("p_request_id", Types.INTEGER, requestId).in("p_user_id", Types.INTEGER, userId).rows(DAMAGE))
				.rows();
		return rows.stream().findFirst();
	}

	public List<DamageLogEntity> findLog(int requestId) {
		return executor.execute(
				ProcCall.of("USP_DAMAGE_LOG_GET").in("p_request_id", Types.INTEGER, requestId).rows(LOG)).rows();
	}

	public List<DamagePhotoEntity> findPhotos(int requestId) {
		return executor.execute(
				ProcCall.of("USP_DAMAGE_PHOTO_GET").in("p_request_id", Types.INTEGER, requestId).rows(PHOTO)).rows();
	}

	/** A tenant passes their own id; the photo is found only if it belongs to one of their requests. */
	public Optional<DamagePhotoEntity> findPhoto(int photoId, Integer userId) {
		List<DamagePhotoEntity> rows = executor.execute(ProcCall.of("USP_DAMAGE_PHOTO_GET_BY_ID")
				.in("p_photo_id", Types.INTEGER, photoId).in("p_user_id", Types.INTEGER, userId).rows(PHOTO_FILE))
				.rows();
		return rows.stream().findFirst();
	}

	// -------------------------------------------------------------------- write

	/** userId is the tenant's own id when the tenant reports, null when the owner raises it. */
	public ProcResult create(int tenancyId, Integer userId, int categoryId, String title, String description,
			Integer actorId) {
		return executor.execute(ProcCall.of("USP_DAMAGE_CREATE").in("p_tenancy_id", Types.INTEGER, tenancyId)
				.in("p_user_id", Types.INTEGER, userId).in("p_category_id", Types.INTEGER, categoryId)
				.in("p_title", Types.VARCHAR, title).in("p_description", Types.VARCHAR, description)
				.in("p_actor_id", Types.INTEGER, actorId).insertOuts());
	}

	public ProcResult insertPhoto(int requestId, Integer userId, String filePath, String stage, Integer actorId) {
		return executor.execute(ProcCall.of("USP_DAMAGE_PHOTO_INSERT").in("p_request_id", Types.INTEGER, requestId)
				.in("p_user_id", Types.INTEGER, userId).in("p_file_path", Types.VARCHAR, filePath)
				.in("p_stage", Types.VARCHAR, stage).in("p_actor_id", Types.INTEGER, actorId).insertOuts());
	}

	/** The result carries OUT p_bill_id (null when nothing was billed). */
	public ProcResult decide(int requestId, int severityId, BigDecimal estimated, BigDecimal tenantPercent,
			String note, Integer actorId) {
		return executor.execute(ProcCall.of("USP_DAMAGE_DECIDE").in("p_request_id", Types.INTEGER, requestId)
				.in("p_severity_id", Types.INTEGER, severityId).in("p_estimated", Types.DECIMAL, estimated)
				.in("p_tenant_percent", Types.DECIMAL, tenantPercent).in("p_note", Types.VARCHAR, note)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts().out("p_bill_id", Types.INTEGER));
	}

	/** The result carries OUT p_bill_id. */
	public ProcResult createBill(int requestId, Integer actorId) {
		return executor.execute(ProcCall.of("USP_DAMAGE_CREATE_BILL").in("p_request_id", Types.INTEGER, requestId)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts().out("p_bill_id", Types.INTEGER));
	}

	public ProcResult reject(int requestId, String reason, Integer actorId) {
		return executor.execute(ProcCall.of("USP_DAMAGE_REJECT").in("p_request_id", Types.INTEGER, requestId)
				.in("p_reason", Types.VARCHAR, reason).in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult changeStatus(int requestId, int toStatus, String comment, Integer actorId) {
		return executor.execute(ProcCall.of("USP_DAMAGE_CHANGE_STATUS").in("p_request_id", Types.INTEGER, requestId)
				.in("p_to_status", Types.INTEGER, toStatus).in("p_comment", Types.VARCHAR, comment)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}
}
