package tech.csm.repository;

import java.math.BigDecimal;
import java.sql.Types;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.BillEntity;
import tech.csm.entity.BillItemEntity;
import tech.csm.entity.BillSummaryEntity;
import tech.csm.util.Db;

/** Calls the USP_BILL_* stored procedures. */
@Repository
public class BillRepository {

	private static final RowMapper<BillEntity> BILL = (rs, i) -> new BillEntity(Db.integer(rs, "int_bill_id"),
			rs.getString("vch_bill_no"), Db.integer(rs, "int_tenancy_id"), Db.integer(rs, "int_unit_id"),
			rs.getString("vch_unit_code"), rs.getString("vch_unit_name"), Db.integer(rs, "int_user_id"),
			rs.getString("vch_tenant_name"), rs.getString("vch_tenant_phone"), Db.date(rs, "dt_period_month"),
			Db.date(rs, "dt_issue_date"), Db.date(rs, "dt_due_date"), Db.decimal(rs, "dec_subtotal"),
			Db.decimal(rs, "dec_late_fee"), Db.decimal(rs, "dec_total_amount"), Db.decimal(rs, "dec_paid_amount"),
			Db.decimal(rs, "dec_outstanding"), Db.decimal(rs, "dec_rent_amount"),
			Db.decimal(rs, "dec_maintenance_amount"), Db.integer(rs, "int_status_id"),
			rs.getString("vch_status_code"), rs.getString("vch_status_name"), Db.integer(rs, "int_days_overdue"),
			Db.dateTime(rs, "dtm_last_paid_at"), rs.getString("vch_last_method"), rs.getString("txt_notes"),
			Db.dateTime(rs, "dtm_created_at"), Db.decimal(rs, "dec_extras_amount"));

	private static final RowMapper<BillItemEntity> ITEM = (rs, i) -> new BillItemEntity(
			Db.integer(rs, "int_bill_item_id"), Db.integer(rs, "int_bill_id"),
			Db.integer(rs, "int_bill_item_type_id"), rs.getString("vch_type_code"), rs.getString("vch_type_name"),
			rs.getString("vch_description"), Db.decimal(rs, "dec_amount"), rs.getString("vch_ref_type"),
			Db.integer(rs, "int_ref_id"));

	private static final RowMapper<BillSummaryEntity> SUMMARY = (rs, i) -> new BillSummaryEntity(
			Db.date(rs, "dt_month"), rs.getLong("int_bills"), Db.decimal(rs, "dec_billed"),
			Db.decimal(rs, "dec_due_this_month"), Db.decimal(rs, "dec_collected"), Db.decimal(rs, "dec_from_advance"),
			Db.decimal(rs, "dec_overdue_amount"), rs.getLong("int_overdue_bills"), rs.getLong("int_paid_bills"),
			rs.getLong("int_unpaid_bills"));

	private final ProcedureExecutor executor;

	public BillRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	// --------------------------------------------------------------------- read

	/** Owner/admin pass userId = null; a tenant passes their own user id and only sees their own bills. */
	public PagedRows<BillEntity> findAll(int page, int size, String search, String status, Integer tenancyId,
			Integer unitId, Integer userId, LocalDate periodFrom, LocalDate periodTo) {
		ProcResult result = executor.execute(ProcCall.of("USP_BILL_GET_ALL").in("p_page", Types.INTEGER, page)
				.in("p_size", Types.INTEGER, size).in("p_search", Types.VARCHAR, search)
				.in("p_status", Types.VARCHAR, status).in("p_tenancy_id", Types.INTEGER, tenancyId)
				.in("p_unit_id", Types.INTEGER, unitId).in("p_user_id", Types.INTEGER, userId)
				.in("p_period_from", Types.DATE, periodFrom == null ? null : java.sql.Date.valueOf(periodFrom))
				.in("p_period_to", Types.DATE, periodTo == null ? null : java.sql.Date.valueOf(periodTo))
				.totalRowsOut().rows(BILL));
		return new PagedRows<>(result.rows(), result.totalRows());
	}

	public Optional<BillEntity> findById(int billId, Integer userId) {
		List<BillEntity> rows = executor.execute(ProcCall.of("USP_BILL_GET_BY_ID").in("p_bill_id", Types.INTEGER, billId)
				.in("p_user_id", Types.INTEGER, userId).rows(BILL)).rows();
		return rows.stream().findFirst();
	}

	public List<BillItemEntity> findItems(int billId) {
		return executor.execute(ProcCall.of("USP_BILL_ITEMS_GET").in("p_bill_id", Types.INTEGER, billId).rows(ITEM))
				.rows();
	}

	public BillSummaryEntity summary(LocalDate month) {
		List<BillSummaryEntity> rows = executor.execute(ProcCall.of("USP_BILL_SUMMARY")
				.in("p_month", Types.DATE, month == null ? null : java.sql.Date.valueOf(month)).rows(SUMMARY)).rows();
		return rows.get(0);
	}

	// -------------------------------------------------------------------- write

	/** The result carries OUT p_created, p_skipped_existing and p_from_advance. */
	public ProcResult generate(LocalDate asOf, LocalDate periodMonth, Integer actorId) {
		return executor.execute(ProcCall.of("USP_BILL_GENERATE")
				.in("p_as_of", Types.DATE, asOf == null ? null : java.sql.Date.valueOf(asOf))
				.in("p_period_month", Types.DATE, periodMonth == null ? null : java.sql.Date.valueOf(periodMonth))
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts().out("p_created", Types.INTEGER)
				.out("p_skipped_existing", Types.INTEGER).out("p_from_advance", Types.INTEGER));
	}

	/** kind is BILL (live tenancy) or DMG (damage bill, tenancy may have ended). itemsJson is a JSON list. */
	public ProcResult createManual(int tenancyId, String kind, LocalDate billDate, LocalDate dueDate,
			String itemsJson, String notes, Integer actorId) {
		return executor.execute(ProcCall.of("USP_BILL_CREATE_MANUAL").in("p_tenancy_id", Types.INTEGER, tenancyId)
				.in("p_kind", Types.VARCHAR, kind)
				.in("p_period_date", Types.DATE, billDate == null ? null : java.sql.Date.valueOf(billDate))
				.in("p_due_date", Types.DATE, dueDate == null ? null : java.sql.Date.valueOf(dueDate))
				.in("p_items", Types.VARCHAR, itemsJson).in("p_notes", Types.VARCHAR, notes)
				.in("p_actor_id", Types.INTEGER, actorId).insertOuts());
	}

	public ProcResult addItem(int billId, int itemTypeId, String description, BigDecimal amount, Integer actorId) {
		return executor.execute(ProcCall.of("USP_BILL_ITEM_ADD").in("p_bill_id", Types.INTEGER, billId)
				.in("p_item_type_id", Types.INTEGER, itemTypeId).in("p_description", Types.VARCHAR, description)
				.in("p_amount", Types.DECIMAL, amount).in("p_actor_id", Types.INTEGER, actorId).insertOuts());
	}

	public ProcResult cancel(int billId, String reason, Integer actorId) {
		return executor.execute(ProcCall.of("USP_BILL_CANCEL").in("p_bill_id", Types.INTEGER, billId)
				.in("p_reason", Types.VARCHAR, reason).in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult recordPayment(int billId, BigDecimal amount, int methodId, String referenceNo, LocalDate paidOn,
			Integer actorId) {
		return executor.execute(ProcCall.of("USP_BILL_RECORD_PAYMENT").in("p_bill_id", Types.INTEGER, billId)
				.in("p_amount", Types.DECIMAL, amount).in("p_method_id", Types.INTEGER, methodId)
				.in("p_reference_no", Types.VARCHAR, referenceNo)
				.in("p_paid_on", Types.DATE, paidOn == null ? null : java.sql.Date.valueOf(paidOn))
				.in("p_actor_id", Types.INTEGER, actorId).insertOuts());
	}

	// ------------------------------------------------------------- daily jobs

	/** The result carries OUT p_updated. */
	public ProcResult markOverdue(LocalDate asOf) {
		return executor.execute(ProcCall.of("USP_BILL_MARK_OVERDUE")
				.in("p_as_of", Types.DATE, asOf == null ? null : java.sql.Date.valueOf(asOf)).writeOuts()
				.out("p_updated", Types.INTEGER));
	}

	/** The result carries OUT p_queued. */
	public ProcResult queueReminders(LocalDate asOf) {
		return executor.execute(ProcCall.of("USP_BILL_QUEUE_REMINDERS")
				.in("p_as_of", Types.DATE, asOf == null ? null : java.sql.Date.valueOf(asOf)).writeOuts()
				.out("p_queued", Types.INTEGER));
	}
}
