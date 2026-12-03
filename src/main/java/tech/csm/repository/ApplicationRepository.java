package tech.csm.repository;

import java.sql.Timestamp;
import java.sql.Types;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.ApplicationDocumentEntity;
import tech.csm.entity.ApplicationEntity;
import tech.csm.entity.ApplicationOccupantEntity;
import tech.csm.entity.ApplicationSummaryEntity;
import tech.csm.entity.PublicApplicationStatusEntity;
import tech.csm.util.Db;

/** Calls the USP_APPLICATION_* stored procedures. */
@Repository
public class ApplicationRepository {

	private static final RowMapper<ApplicationEntity> APPLICATION = (rs, i) -> new ApplicationEntity(
			Db.integer(rs, "int_application_id"), rs.getString("vch_application_no"), Db.integer(rs, "int_unit_id"),
			rs.getString("vch_unit_code"), rs.getString("vch_unit_name"), rs.getString("vch_applicant_name"),
			rs.getString("vch_phone"), rs.getString("vch_email"), rs.getString("vch_occupation"),
			rs.getString("vch_employer"), Db.integer(rs, "int_family_members"), Db.flag(rs, "tny_has_pets"),
			Db.date(rs, "dt_preferred_move_in"), Db.integer(rs, "int_expected_stay_months"),
			rs.getString("txt_message"), Db.integer(rs, "int_advance_months"), Db.decimal(rs, "dec_advance_amount"),
			Db.decimal(rs, "dec_monthly_rent"), Db.decimal(rs, "dec_maintenance_charge"),
			Db.integer(rs, "int_status_id"), rs.getString("vch_status_code"), rs.getString("vch_status_name"),
			Db.dateTime(rs, "dtm_visit_at"), rs.getString("txt_owner_note"), rs.getString("txt_rejection_reason"),
			Db.integer(rs, "int_user_id"), Db.integer(rs, "int_reviewed_by"), rs.getString("vch_reviewed_by_name"),
			Db.dateTime(rs, "dtm_reviewed_at"), rs.getString("vch_advance_status"),
			Db.integer(rs, "int_occupant_count"), Db.integer(rs, "int_photo_document_id"),
			Db.integer(rs, "int_tenancy_id"), Db.dateTime(rs, "dtm_created_at"), Db.dateTime(rs, "dtm_updated_at"));

	private static final RowMapper<ApplicationOccupantEntity> OCCUPANT = (rs, i) -> new ApplicationOccupantEntity(
			Db.integer(rs, "int_application_occupant_id"), Db.integer(rs, "int_application_id"),
			rs.getString("vch_name"), rs.getString("vch_relation"), Db.integer(rs, "int_age"));

	private static final RowMapper<ApplicationDocumentEntity> DOCUMENT = (rs, i) -> new ApplicationDocumentEntity(
			Db.integer(rs, "int_application_document_id"), Db.integer(rs, "int_application_id"),
			Db.integer(rs, "int_document_type_id"), rs.getString("vch_document_type_code"),
			rs.getString("vch_document_type_name"), rs.getString("vch_file_path"), rs.getString("vch_original_name"),
			Db.flag(rs, "tny_is_verified"), Db.dateTime(rs, "dtm_created_at"));

	private static final RowMapper<PublicApplicationStatusEntity> PUBLIC_STATUS = (rs, i) -> new PublicApplicationStatusEntity(
			Db.integer(rs, "int_application_id"), rs.getString("vch_application_no"),
			rs.getString("vch_applicant_name"), Db.integer(rs, "int_unit_id"), rs.getString("vch_unit_code"),
			rs.getString("vch_unit_name"), Db.integer(rs, "int_status_id"), rs.getString("vch_status_code"),
			rs.getString("vch_status_name"), Db.integer(rs, "int_advance_months"),
			Db.decimal(rs, "dec_advance_amount"), rs.getString("vch_advance_status"), Db.dateTime(rs, "dtm_visit_at"),
			rs.getString("txt_rejection_reason"), Db.dateTime(rs, "dtm_created_at"));

	private static final RowMapper<ApplicationSummaryEntity> SUMMARY = (rs, i) -> new ApplicationSummaryEntity(
			rs.getLong("int_total"), rs.getLong("int_pending"), rs.getLong("int_visit_scheduled"),
			rs.getLong("int_approved"), rs.getLong("int_rejected"), rs.getLong("int_withdrawn"),
			rs.getLong("int_open_advance_paid"), rs.getLong("int_open_advance_unpaid"),
			rs.getLong("int_refunds_due"));

	private final ProcedureExecutor executor;

	public ApplicationRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	// ------------------------------------------------------------------- submit

	/** The result carries OUT p_application_no, p_advance_months and p_advance_amount. */
	public ProcResult submit(int unitId, String applicantName, String phone, String email, String occupation,
			String employer, int familyMembers, boolean hasPets, LocalDate preferredMoveIn,
			Integer expectedStayMonths, String applicantMessage, String occupantsJson, String photoPath,
			String photoOriginalName) {
		return executor.execute(ProcCall.of("USP_APPLICATION_SUBMIT").in("p_unit_id", Types.INTEGER, unitId)
				.in("p_applicant_name", Types.VARCHAR, applicantName).in("p_phone", Types.VARCHAR, phone)
				.in("p_email", Types.VARCHAR, email).in("p_occupation", Types.VARCHAR, occupation)
				.in("p_employer", Types.VARCHAR, employer).in("p_family_members", Types.INTEGER, familyMembers)
				.in("p_has_pets", Types.TINYINT, Db.bit(hasPets))
				.in("p_preferred_move_in", Types.DATE,
						preferredMoveIn == null ? null : java.sql.Date.valueOf(preferredMoveIn))
				.in("p_expected_stay_months", Types.INTEGER, expectedStayMonths)
				.in("p_applicant_message", Types.VARCHAR, applicantMessage)
				.in("p_occupants", Types.VARCHAR, occupantsJson).in("p_photo_path", Types.VARCHAR, photoPath)
				.in("p_photo_original_name", Types.VARCHAR, photoOriginalName).insertOuts()
				.out("p_application_no", Types.VARCHAR).out("p_advance_months", Types.INTEGER)
				.out("p_advance_amount", Types.DECIMAL));
	}

	// --------------------------------------------------------------------- read

	public PagedRows<ApplicationEntity> findAll(int page, int size, String search, Integer statusId, Integer unitId,
			String advanceStatus, LocalDate from, LocalDate to) {
		ProcResult result = executor.execute(ProcCall.of("USP_APPLICATION_GET_ALL")
				.in("p_page", Types.INTEGER, page).in("p_size", Types.INTEGER, size)
				.in("p_search", Types.VARCHAR, search).in("p_status_id", Types.INTEGER, statusId)
				.in("p_unit_id", Types.INTEGER, unitId).in("p_advance_status", Types.VARCHAR, advanceStatus)
				.in("p_from_date", Types.DATE, from == null ? null : java.sql.Date.valueOf(from))
				.in("p_to_date", Types.DATE, to == null ? null : java.sql.Date.valueOf(to)).totalRowsOut()
				.rows(APPLICATION));
		return new PagedRows<>(result.rows(), result.totalRows());
	}

	public Optional<ApplicationEntity> findById(int applicationId) {
		List<ApplicationEntity> rows = executor.execute(ProcCall.of("USP_APPLICATION_GET_BY_ID")
				.in("p_application_id", Types.INTEGER, applicationId).rows(APPLICATION)).rows();
		return rows.stream().findFirst();
	}

	public List<ApplicationOccupantEntity> findOccupants(int applicationId) {
		return executor.execute(ProcCall.of("USP_APPLICATION_OCCUPANTS_GET")
				.in("p_application_id", Types.INTEGER, applicationId).rows(OCCUPANT)).rows();
	}

	public List<ApplicationDocumentEntity> findDocuments(int applicationId) {
		return executor.execute(ProcCall.of("USP_APPLICATION_DOCUMENTS_GET")
				.in("p_application_id", Types.INTEGER, applicationId).rows(DOCUMENT)).rows();
	}

	public Optional<ApplicationDocumentEntity> findDocument(int documentId) {
		List<ApplicationDocumentEntity> rows = executor.execute(ProcCall.of("USP_APPLICATION_DOCUMENT_GET_BY_ID")
				.in("p_document_id", Types.INTEGER, documentId).rows(DOCUMENT)).rows();
		return rows.stream().findFirst();
	}

	public ApplicationSummaryEntity summary() {
		List<ApplicationSummaryEntity> rows = executor.execute(ProcCall.of("USP_APPLICATION_SUMMARY").rows(SUMMARY))
				.rows();
		return rows.get(0);
	}

	public Optional<PublicApplicationStatusEntity> findPublicStatus(String applicationNo, String phone) {
		List<PublicApplicationStatusEntity> rows = executor.execute(ProcCall.of("USP_APPLICATION_PUBLIC_STATUS")
				.in("p_application_no", Types.VARCHAR, applicationNo).in("p_phone", Types.VARCHAR, phone)
				.rows(PUBLIC_STATUS)).rows();
		return rows.stream().findFirst();
	}

	// ---------------------------------------------------------------- decisions

	public ProcResult scheduleVisit(int applicationId, LocalDateTime visitAt, String note, Integer actorId) {
		return executor.execute(ProcCall.of("USP_APPLICATION_SCHEDULE_VISIT")
				.in("p_application_id", Types.INTEGER, applicationId)
				.in("p_visit_at", Types.TIMESTAMP, visitAt == null ? null : Timestamp.valueOf(visitAt))
				.in("p_owner_note", Types.VARCHAR, note).in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	/** The result carries OUT p_tenancy_id, p_user_id and p_rejected_others. */
	public ProcResult approve(int applicationId, LocalDate startDate, String note, Integer actorId) {
		return executor.execute(ProcCall.of("USP_APPLICATION_APPROVE")
				.in("p_application_id", Types.INTEGER, applicationId)
				.in("p_start_date", Types.DATE, startDate == null ? null : java.sql.Date.valueOf(startDate))
				.in("p_owner_note", Types.VARCHAR, note).in("p_actor_id", Types.INTEGER, actorId).writeOuts()
				.out("p_tenancy_id", Types.INTEGER).out("p_user_id", Types.INTEGER)
				.out("p_rejected_others", Types.INTEGER));
	}

	public ProcResult reject(int applicationId, String reason, Integer actorId) {
		return executor.execute(ProcCall.of("USP_APPLICATION_REJECT")
				.in("p_application_id", Types.INTEGER, applicationId).in("p_reason", Types.VARCHAR, reason)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult withdraw(int applicationId, String note, Integer actorId) {
		return executor.execute(ProcCall.of("USP_APPLICATION_WITHDRAW")
				.in("p_application_id", Types.INTEGER, applicationId).in("p_note", Types.VARCHAR, note)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult recordRefund(int applicationId, int methodId, String referenceNo, Integer actorId) {
		return executor.execute(ProcCall.of("USP_APPLICATION_RECORD_REFUND")
				.in("p_application_id", Types.INTEGER, applicationId).in("p_method_id", Types.INTEGER, methodId)
				.in("p_reference_no", Types.VARCHAR, referenceNo).in("p_actor_id", Types.INTEGER, actorId)
				.insertOuts());
	}
}
