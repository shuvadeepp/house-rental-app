package tech.csm.repository;

import java.math.BigDecimal;
import java.sql.Types;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.TenancyEntity;
import tech.csm.util.Db;

/** Calls the USP_TENANCY_* stored procedures. */
@Repository
public class TenancyRepository {

	private static final RowMapper<TenancyEntity> TENANCY = (rs, i) -> {
		Integer damage = Db.integer(rs, "tny_damage_found");
		return new TenancyEntity(Db.integer(rs, "int_tenancy_id"), Db.integer(rs, "int_unit_id"),
				rs.getString("vch_unit_code"), rs.getString("vch_unit_name"), Db.integer(rs, "int_user_id"),
				rs.getString("vch_tenant_name"), rs.getString("vch_tenant_phone"),
				Db.integer(rs, "int_application_id"), rs.getString("vch_application_no"),
				Db.date(rs, "dt_start_date"), Db.date(rs, "dt_end_date"), Db.decimal(rs, "dec_monthly_rent"),
				Db.decimal(rs, "dec_maintenance_charge"), Db.decimal(rs, "dec_advance_amount"),
				Db.integer(rs, "int_advance_months"), Db.date(rs, "dt_advance_paid_on"),
				Db.integer(rs, "int_billing_day"), Db.integer(rs, "int_due_day"), Db.date(rs, "dt_notice_date"),
				Db.date(rs, "dt_move_out_date"), Db.integer(rs, "int_days_left"),
				Db.integer(rs, "int_move_out_changed_by"), rs.getString("vch_move_out_changed_by_name"),
				rs.getString("txt_move_out_change_reason"), rs.getString("vch_ended_reason"),
				Db.date(rs, "dt_inspected_on"), Db.integer(rs, "int_inspected_by"),
				rs.getString("vch_inspected_by_name"), damage == null ? null : damage == 1,
				rs.getString("txt_inspection_notes"), Db.integer(rs, "int_status_id"),
				rs.getString("vch_status_code"), rs.getString("vch_status_name"), Db.decimal(rs, "dec_advance_used"),
				Db.decimal(rs, "dec_deposit_refunded"), Db.decimal(rs, "dec_advance_left"),
				Db.decimal(rs, "dec_outstanding"), Db.integer(rs, "int_unpaid_bills"),
				Db.dateTime(rs, "dtm_created_at"));
	};

	private final ProcedureExecutor executor;

	public TenancyRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	// --------------------------------------------------------------------- read

	/** Owner/admin pass userId = null; a tenant passes their own user id and only sees their own tenancies. */
	public PagedRows<TenancyEntity> findAll(int page, int size, String search, String status, Integer unitId,
			Integer userId, String inspection) {
		ProcResult result = executor.execute(ProcCall.of("USP_TENANCY_GET_ALL").in("p_page", Types.INTEGER, page)
				.in("p_size", Types.INTEGER, size).in("p_search", Types.VARCHAR, search)
				.in("p_status", Types.VARCHAR, status).in("p_unit_id", Types.INTEGER, unitId)
				.in("p_user_id", Types.INTEGER, userId).in("p_inspection", Types.VARCHAR, inspection).totalRowsOut()
				.rows(TENANCY));
		return new PagedRows<>(result.rows(), result.totalRows());
	}

	public Optional<TenancyEntity> findById(int tenancyId, Integer userId) {
		List<TenancyEntity> rows = executor.execute(ProcCall.of("USP_TENANCY_GET_BY_ID")
				.in("p_tenancy_id", Types.INTEGER, tenancyId).in("p_user_id", Types.INTEGER, userId).rows(TENANCY))
				.rows();
		return rows.stream().findFirst();
	}

	// -------------------------------------------------------------------- write

	/** userId is the tenant's own id when the tenant presses the button, null when the owner does it. */
	public ProcResult giveNotice(int tenancyId, Integer userId, LocalDate moveOutDate, String note, Integer actorId) {
		return executor.execute(ProcCall.of("USP_TENANCY_GIVE_NOTICE").in("p_tenancy_id", Types.INTEGER, tenancyId)
				.in("p_user_id", Types.INTEGER, userId)
				.in("p_move_out_date", Types.DATE, moveOutDate == null ? null : java.sql.Date.valueOf(moveOutDate))
				.in("p_note", Types.VARCHAR, note).in("p_actor_id", Types.INTEGER, actorId).writeOuts()
				.out("p_move_out", Types.DATE));
	}

	public ProcResult changeMoveOut(int tenancyId, LocalDate moveOutDate, String reason, Integer actorId) {
		return executor.execute(ProcCall.of("USP_TENANCY_CHANGE_MOVE_OUT").in("p_tenancy_id", Types.INTEGER, tenancyId)
				.in("p_move_out_date", Types.DATE, moveOutDate == null ? null : java.sql.Date.valueOf(moveOutDate))
				.in("p_reason", Types.VARCHAR, reason).in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult recordInspection(int tenancyId, LocalDate inspectedOn, Boolean damageFound, String notes,
			Integer actorId) {
		return executor.execute(ProcCall.of("USP_TENANCY_RECORD_INSPECTION").in("p_tenancy_id", Types.INTEGER, tenancyId)
				.in("p_inspected_on", Types.DATE, inspectedOn == null ? null : java.sql.Date.valueOf(inspectedOn))
				.in("p_damage_found", Types.TINYINT, Db.bit(damageFound)).in("p_notes", Types.VARCHAR, notes)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	/** tenancyId null = every tenancy that is due (the nightly job). The result carries OUT p_ended. */
	public ProcResult endDue(LocalDate cutoff, Integer tenancyId, Integer actorId) {
		return executor.execute(ProcCall.of("USP_TENANCY_END_DUE")
				.in("p_cutoff", Types.DATE, cutoff == null ? null : java.sql.Date.valueOf(cutoff))
				.in("p_tenancy_id", Types.INTEGER, tenancyId).in("p_actor_id", Types.INTEGER, actorId).writeOuts()
				.out("p_ended", Types.INTEGER));
	}

	public ProcResult recordRefund(int tenancyId, BigDecimal amount, int methodId, String referenceNo, Integer actorId) {
		return executor.execute(ProcCall.of("USP_TENANCY_RECORD_REFUND").in("p_tenancy_id", Types.INTEGER, tenancyId)
				.in("p_amount", Types.DECIMAL, amount).in("p_method_id", Types.INTEGER, methodId)
				.in("p_reference_no", Types.VARCHAR, referenceNo).in("p_actor_id", Types.INTEGER, actorId)
				.insertOuts());
	}
}
