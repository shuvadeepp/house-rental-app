package tech.csm.repository;

import java.sql.Types;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.AgreementTemplateEntity;
import tech.csm.entity.AgreementVersionEntity;
import tech.csm.util.Db;

/** Calls the USP_AGREEMENT_* stored procedures. */
@Repository
public class AgreementRepository {

	private static final RowMapper<AgreementTemplateEntity> TEMPLATE_LIST = (rs, i) -> new AgreementTemplateEntity(
			Db.integer(rs, "int_agreement_template_id"), rs.getString("vch_name"), Db.integer(rs, "int_version"),
			Db.flag(rs, "tny_is_default"), Db.flag(rs, "tny_is_active"), Db.integer(rs, "int_body_length"), null,
			Db.dateTime(rs, "dtm_created_at"), Db.dateTime(rs, "dtm_updated_at"));

	private static final RowMapper<AgreementTemplateEntity> TEMPLATE = (rs, i) -> {
		String body = rs.getString("txt_body");
		return new AgreementTemplateEntity(Db.integer(rs, "int_agreement_template_id"), rs.getString("vch_name"),
				Db.integer(rs, "int_version"), Db.flag(rs, "tny_is_default"), Db.flag(rs, "tny_is_active"),
				body == null ? 0 : body.length(), body, Db.dateTime(rs, "dtm_created_at"),
				Db.dateTime(rs, "dtm_updated_at"));
	};

	/** The list of versions of one tenancy: no text, no unit/tenant columns. */
	private static final RowMapper<AgreementVersionEntity> VERSION_LIST = (rs, i) -> new AgreementVersionEntity(
			Db.integer(rs, "int_agreement_version_id"), Db.integer(rs, "int_tenancy_id"),
			Db.integer(rs, "int_version_no"), rs.getString("vch_change_note"), Db.flag(rs, "tny_is_current"),
			Db.dateTime(rs, "dtm_accepted_at"), rs.getString("vch_accepted_ip"), Db.integer(rs, "int_changed_by"),
			rs.getString("vch_changed_by_name"), Db.flag(rs, "tny_has_pdf"), null, null,
			Db.integer(rs, "int_body_length"), Db.dateTime(rs, "dtm_created_at"), null, null, null, null, null);

	/** One version with its text and the unit/tenant it belongs to. */
	private static final RowMapper<AgreementVersionEntity> VERSION = (rs, i) -> {
		String body = rs.getString("txt_body");
		return new AgreementVersionEntity(Db.integer(rs, "int_agreement_version_id"),
				Db.integer(rs, "int_tenancy_id"), Db.integer(rs, "int_version_no"), rs.getString("vch_change_note"),
				Db.flag(rs, "tny_is_current"), Db.dateTime(rs, "dtm_accepted_at"), rs.getString("vch_accepted_ip"),
				Db.integer(rs, "int_changed_by"), rs.getString("vch_changed_by_name"), Db.flag(rs, "tny_has_pdf"),
				rs.getString("vch_pdf_path"), body, body == null ? 0 : body.length(),
				Db.dateTime(rs, "dtm_created_at"), Db.integer(rs, "int_unit_id"), rs.getString("vch_unit_code"),
				rs.getString("vch_unit_name"), Db.integer(rs, "int_user_id"), rs.getString("vch_tenant_name"));
	};

	private final ProcedureExecutor executor;

	public AgreementRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	// ---------------------------------------------------------------- templates

	public List<AgreementTemplateEntity> findTemplates(boolean includeInactive) {
		return executor.execute(ProcCall.of("USP_AGREEMENT_TEMPLATE_GET_ALL")
				.in("p_include_inactive", Types.TINYINT, includeInactive ? 1 : 0).rows(TEMPLATE_LIST)).rows();
	}

	public Optional<AgreementTemplateEntity> findTemplate(int templateId) {
		List<AgreementTemplateEntity> rows = executor.execute(ProcCall.of("USP_AGREEMENT_TEMPLATE_GET_BY_ID")
				.in("p_template_id", Types.INTEGER, templateId).rows(TEMPLATE)).rows();
		return rows.stream().findFirst();
	}

	public ProcResult createTemplate(String name, String body, boolean makeDefault, Integer actorId) {
		return executor.execute(ProcCall.of("USP_AGREEMENT_TEMPLATE_CREATE").in("p_name", Types.VARCHAR, name)
				.in("p_body", Types.LONGVARCHAR, body).in("p_make_default", Types.TINYINT, makeDefault ? 1 : 0)
				.in("p_actor_id", Types.INTEGER, actorId).insertOuts());
	}

	public ProcResult updateTemplate(int templateId, String name, String body, Integer actorId) {
		return executor.execute(ProcCall.of("USP_AGREEMENT_TEMPLATE_UPDATE").in("p_template_id", Types.INTEGER, templateId)
				.in("p_name", Types.VARCHAR, name).in("p_body", Types.LONGVARCHAR, body)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult setDefaultTemplate(int templateId, Integer actorId) {
		return executor.execute(ProcCall.of("USP_AGREEMENT_TEMPLATE_SET_DEFAULT")
				.in("p_template_id", Types.INTEGER, templateId).in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult deleteTemplate(int templateId, Integer actorId) {
		return executor.execute(ProcCall.of("USP_AGREEMENT_TEMPLATE_DELETE").in("p_template_id", Types.INTEGER, templateId)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	// ------------------------------------------------------ agreements of a tenancy

	/** A tenant passes their own user id; null for owner/admin. */
	public List<AgreementVersionEntity> findByTenancy(int tenancyId, Integer userId) {
		return executor.execute(ProcCall.of("USP_AGREEMENT_GET_BY_TENANCY").in("p_tenancy_id", Types.INTEGER, tenancyId)
				.in("p_user_id", Types.INTEGER, userId).rows(VERSION_LIST)).rows();
	}

	public Optional<AgreementVersionEntity> findById(int versionId, Integer userId) {
		List<AgreementVersionEntity> rows = executor.execute(ProcCall.of("USP_AGREEMENT_GET_BY_ID")
				.in("p_version_id", Types.INTEGER, versionId).in("p_user_id", Types.INTEGER, userId).rows(VERSION))
				.rows();
		return rows.stream().findFirst();
	}

	public Optional<AgreementVersionEntity> findCurrentFor(int userId) {
		List<AgreementVersionEntity> rows = executor.execute(ProcCall.of("USP_AGREEMENT_GET_CURRENT_FOR_USER")
				.in("p_user_id", Types.INTEGER, userId).rows(VERSION)).rows();
		return rows.stream().findFirst();
	}

	/** templateId null = the default template. */
	public ProcResult generate(int tenancyId, Integer templateId, String note, Integer actorId) {
		return executor.execute(ProcCall.of("USP_AGREEMENT_GENERATE").in("p_tenancy_id", Types.INTEGER, tenancyId)
				.in("p_template_id", Types.INTEGER, templateId).in("p_note", Types.VARCHAR, note)
				.in("p_actor_id", Types.INTEGER, actorId).insertOuts());
	}

	public ProcResult saveVersion(int tenancyId, String body, String note, Integer actorId) {
		return executor.execute(ProcCall.of("USP_AGREEMENT_SAVE_VERSION").in("p_tenancy_id", Types.INTEGER, tenancyId)
				.in("p_body", Types.LONGVARCHAR, body).in("p_note", Types.VARCHAR, note)
				.in("p_actor_id", Types.INTEGER, actorId).insertOuts());
	}

	public ProcResult accept(int versionId, int userId, String ip) {
		return executor.execute(ProcCall.of("USP_AGREEMENT_ACCEPT").in("p_version_id", Types.INTEGER, versionId)
				.in("p_user_id", Types.INTEGER, userId).in("p_ip", Types.VARCHAR, ip).writeOuts());
	}

	public ProcResult setPdf(int versionId, String pdfPath) {
		return executor.execute(ProcCall.of("USP_AGREEMENT_SET_PDF").in("p_version_id", Types.INTEGER, versionId)
				.in("p_pdf_path", Types.VARCHAR, pdfPath).writeOuts());
	}
}
