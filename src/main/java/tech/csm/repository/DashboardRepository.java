package tech.csm.repository;

import java.sql.Types;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.DashboardRows.MoveOut;
import tech.csm.entity.DashboardRows.OverdueBill;
import tech.csm.entity.DashboardRows.RecentApplication;
import tech.csm.entity.DashboardRows.Summary;
import tech.csm.entity.DashboardRows.TenantOverview;
import tech.csm.entity.DashboardRows.TrendMonth;
import tech.csm.util.Db;

/** Calls the read-only USP_DASHBOARD_* stored procedures. */
@Repository
public class DashboardRepository {

	private static final RowMapper<Summary> SUMMARY = (rs, i) -> new Summary(Db.date(rs, "dt_month"),
			rs.getInt("int_units_total"), rs.getInt("int_units_occupied"), rs.getInt("int_units_available"),
			rs.getInt("int_units_not_for_rent"), rs.getInt("int_units_listed"), rs.getInt("int_tenancies_live"),
			rs.getInt("int_notices_given"), rs.getInt("int_move_outs_next_30_days"), rs.getInt("int_active_tenants"),
			Db.decimal(rs, "dec_monthly_rent_roll"), rs.getInt("int_bills_this_month"),
			Db.decimal(rs, "dec_billed_this_month"), Db.decimal(rs, "dec_rent_due_this_month"),
			Db.decimal(rs, "dec_collected_this_month"), Db.decimal(rs, "dec_from_advance_this_month"),
			Db.decimal(rs, "dec_overdue_amount"), rs.getInt("int_overdue_bills"),
			rs.getInt("int_paid_bills_this_month"), rs.getInt("int_unpaid_bills_this_month"),
			rs.getInt("int_applications_pending"), rs.getInt("int_applications_visit_scheduled"),
			rs.getInt("int_applications_ready_to_decide"), rs.getInt("int_refunds_due"), rs.getInt("int_damage_open"),
			rs.getInt("int_damage_awaiting_decision"), rs.getInt("int_notifications_queued"),
			rs.getInt("int_notifications_failed"));

	private static final RowMapper<OverdueBill> OVERDUE = (rs, i) -> new OverdueBill(Db.integer(rs, "int_bill_id"),
			rs.getString("vch_bill_no"), Db.integer(rs, "int_tenancy_id"), rs.getString("vch_unit_code"),
			rs.getString("vch_tenant_name"), rs.getString("vch_tenant_phone"), Db.date(rs, "dt_period_month"),
			Db.date(rs, "dt_due_date"), Db.decimal(rs, "dec_outstanding"), rs.getInt("int_days_overdue"));

	private static final RowMapper<RecentApplication> APPLICATION = (rs, i) -> new RecentApplication(
			Db.integer(rs, "int_application_id"), rs.getString("vch_application_no"),
			rs.getString("vch_applicant_name"), rs.getString("vch_phone"), rs.getString("vch_unit_code"),
			rs.getString("vch_unit_name"), rs.getString("vch_status_code"), rs.getString("vch_status_name"),
			Db.decimal(rs, "dec_advance_amount"), Db.flag(rs, "tny_advance_paid"), Db.dateTime(rs, "dtm_visit_at"),
			Db.dateTime(rs, "dtm_created_at"));

	private static final RowMapper<MoveOut> MOVE_OUT = (rs, i) -> new MoveOut(Db.integer(rs, "int_tenancy_id"),
			rs.getString("vch_unit_code"), rs.getString("vch_unit_name"), rs.getString("vch_tenant_name"),
			rs.getString("vch_tenant_phone"), Db.date(rs, "dt_notice_date"), Db.date(rs, "dt_move_out_date"),
			rs.getInt("int_days_left"));

	private static final RowMapper<TrendMonth> TREND = (rs, i) -> new TrendMonth(Db.date(rs, "dt_month"),
			Db.decimal(rs, "dec_billed"), Db.decimal(rs, "dec_collected"), Db.decimal(rs, "dec_from_advance"));

	private static final RowMapper<TenantOverview> TENANT = (rs, i) -> new TenantOverview(
			Db.integer(rs, "int_user_id"), rs.getString("vch_tenant_name"), Db.integer(rs, "int_tenancy_id"),
			Db.integer(rs, "int_unit_id"), rs.getString("vch_unit_code"), rs.getString("vch_unit_name"),
			rs.getString("vch_tenancy_status_code"), Db.decimal(rs, "dec_monthly_rent"),
			Db.decimal(rs, "dec_maintenance_charge"), Db.decimal(rs, "dec_advance_amount"),
			Db.integer(rs, "int_advance_months"), Db.date(rs, "dt_start_date"), Db.date(rs, "dt_end_date"),
			Db.date(rs, "dt_notice_date"), Db.date(rs, "dt_move_out_date"), Db.decimal(rs, "dec_outstanding"),
			rs.getInt("int_overdue_bills"), Db.integer(rs, "int_next_bill_id"), Db.date(rs, "dt_next_due_date"),
			Db.decimal(rs, "dec_next_due_amount"), rs.getInt("int_unread_notifications"));

	private final ProcedureExecutor executor;

	public DashboardRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	public Summary summary(LocalDate month) {
		List<Summary> rows = executor.execute(ProcCall.of("USP_DASHBOARD_SUMMARY")
				.in("p_month", Types.DATE, month == null ? null : java.sql.Date.valueOf(month)).rows(SUMMARY)).rows();
		return rows.get(0);
	}

	public List<OverdueBill> overdueBills(int limit) {
		return executor.execute(ProcCall.of("USP_DASHBOARD_OVERDUE_BILLS").in("p_limit", Types.INTEGER, limit)
				.rows(OVERDUE)).rows();
	}

	public List<RecentApplication> recentApplications(int limit) {
		return executor.execute(ProcCall.of("USP_DASHBOARD_RECENT_APPLICATIONS").in("p_limit", Types.INTEGER, limit)
				.rows(APPLICATION)).rows();
	}

	public List<MoveOut> upcomingMoveOuts(int days, int limit) {
		return executor.execute(ProcCall.of("USP_DASHBOARD_UPCOMING_MOVE_OUTS").in("p_days", Types.INTEGER, days)
				.in("p_limit", Types.INTEGER, limit).rows(MOVE_OUT)).rows();
	}

	public List<TrendMonth> monthlyTrend(int months) {
		return executor.execute(ProcCall.of("USP_DASHBOARD_MONTHLY_TREND").in("p_months", Types.INTEGER, months)
				.rows(TREND)).rows();
	}

	public Optional<TenantOverview> tenant(int userId) {
		List<TenantOverview> rows = executor.execute(ProcCall.of("USP_DASHBOARD_TENANT")
				.in("p_user_id", Types.INTEGER, userId).rows(TENANT)).rows();
		return rows.stream().findFirst();
	}
}
