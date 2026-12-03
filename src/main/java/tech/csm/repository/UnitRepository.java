package tech.csm.repository;

import java.math.BigDecimal;
import java.sql.Types;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.PublicUnitEntity;
import tech.csm.entity.UnitEntity;
import tech.csm.entity.UnitOption;
import tech.csm.util.Db;

/** Calls the USP_UNIT_* stored procedures. */
@Repository
public class UnitRepository {

	private static final RowMapper<UnitEntity> UNIT = (rs, i) -> new UnitEntity(Db.integer(rs, "int_unit_id"),
			rs.getString("vch_code"), rs.getString("vch_name"), rs.getString("txt_description"),
			Db.integer(rs, "int_floor_id"), rs.getString("vch_floor_name"), Db.integer(rs, "int_bedrooms"),
			Db.integer(rs, "int_bathrooms"), Db.integer(rs, "int_area_sqft"), Db.decimal(rs, "dec_monthly_rent"),
			Db.decimal(rs, "dec_maintenance_charge"), Db.decimal(rs, "dec_security_deposit"), Db.integer(rs, "int_advance_months"),
			rs.getString("jsn_amenities"), Db.integer(rs, "int_status_id"), rs.getString("vch_status_code"),
			rs.getString("vch_status_name"), Db.flag(rs, "tny_is_listed"), Db.date(rs, "dt_listed_from"),
			Db.flag(rs, "tny_is_active"), Db.integer(rs, "int_photo_count"), Db.integer(rs, "int_cover_photo_id"),
			Db.integer(rs, "int_tenancy_id"), rs.getString("vch_tenant_name"), Db.date(rs, "dt_agreement_end"),
			Db.dateTime(rs, "dtm_created_at"), Db.dateTime(rs, "dtm_updated_at"));

	private static final RowMapper<PublicUnitEntity> PUBLIC_UNIT = (rs, i) -> new PublicUnitEntity(
			Db.integer(rs, "int_unit_id"), rs.getString("vch_code"), rs.getString("vch_name"),
			rs.getString("txt_description"), Db.integer(rs, "int_floor_id"), rs.getString("vch_floor_name"),
			Db.integer(rs, "int_bedrooms"), Db.integer(rs, "int_bathrooms"), Db.integer(rs, "int_area_sqft"),
			Db.decimal(rs, "dec_monthly_rent"), Db.decimal(rs, "dec_maintenance_charge"),
			rs.getString("jsn_amenities"), Db.integer(rs, "int_advance_months"),
			Db.decimal(rs, "dec_advance_amount"), Db.integer(rs, "int_photo_count"),
			Db.integer(rs, "int_cover_photo_id"), Db.date(rs, "dt_listed_from"));

	private static final RowMapper<UnitOption> OPTION = (rs, i) -> new UnitOption(Db.integer(rs, "int_unit_id"),
			rs.getString("vch_code"), rs.getString("vch_name"), Db.integer(rs, "int_status_id"),
			rs.getString("vch_status_code"));

	private final ProcedureExecutor executor;

	public UnitRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	public List<UnitOption> dropdown() {
		return executor.execute(ProcCall.of("USP_UNIT_DROPDOWN").rows(OPTION)).rows();
	}

	public PagedRows<UnitEntity> findAll(int page, int size, String search, Integer floorId, Integer statusId,
			Boolean listed, boolean includeInactive) {
		ProcResult result = executor.execute(ProcCall.of("USP_UNIT_GET_ALL").in("p_page", Types.INTEGER, page)
				.in("p_size", Types.INTEGER, size).in("p_search", Types.VARCHAR, search)
				.in("p_floor_id", Types.INTEGER, floorId).in("p_status_id", Types.INTEGER, statusId)
				.in("p_listed", Types.TINYINT, Db.bit(listed))
				.in("p_include_inactive", Types.TINYINT, Db.bit(includeInactive)).totalRowsOut().rows(UNIT));
		return new PagedRows<>(result.rows(), result.totalRows());
	}

	public Optional<UnitEntity> findById(int unitId) {
		List<UnitEntity> rows = executor
				.execute(ProcCall.of("USP_UNIT_GET_BY_ID").in("p_unit_id", Types.INTEGER, unitId).rows(UNIT))
				.rows();
		return rows.stream().findFirst();
	}

	public ProcResult insert(String code, String name, String description, int floorId, int bedrooms,
			int bathrooms, Integer areaSqft, BigDecimal monthlyRent, BigDecimal maintenance,
			BigDecimal securityDeposit, Integer advanceMonths, String amenitiesJson, Integer actorId) {
		return executor.execute(ProcCall.of("USP_UNIT_INSERT").in("p_code", Types.VARCHAR, code)
				.in("p_name", Types.VARCHAR, name).in("p_description", Types.VARCHAR, description)
				.in("p_floor_id", Types.INTEGER, floorId).in("p_bedrooms", Types.INTEGER, bedrooms)
				.in("p_bathrooms", Types.INTEGER, bathrooms).in("p_area_sqft", Types.INTEGER, areaSqft)
				.in("p_monthly_rent", Types.DECIMAL, monthlyRent).in("p_maintenance", Types.DECIMAL, maintenance)
				.in("p_security_deposit", Types.DECIMAL, securityDeposit)
				.in("p_advance_months", Types.INTEGER, advanceMonths)
				.in("p_amenities", Types.VARCHAR, amenitiesJson).in("p_actor_id", Types.INTEGER, actorId)
				.insertOuts());
	}

	public ProcResult update(int unitId, String name, String description, int floorId, int bedrooms,
			int bathrooms, Integer areaSqft, BigDecimal monthlyRent, BigDecimal maintenance,
			BigDecimal securityDeposit, Integer advanceMonths, String amenitiesJson, Integer actorId) {
		return executor.execute(ProcCall.of("USP_UNIT_UPDATE").in("p_unit_id", Types.INTEGER, unitId)
				.in("p_name", Types.VARCHAR, name).in("p_description", Types.VARCHAR, description)
				.in("p_floor_id", Types.INTEGER, floorId).in("p_bedrooms", Types.INTEGER, bedrooms)
				.in("p_bathrooms", Types.INTEGER, bathrooms).in("p_area_sqft", Types.INTEGER, areaSqft)
				.in("p_monthly_rent", Types.DECIMAL, monthlyRent).in("p_maintenance", Types.DECIMAL, maintenance)
				.in("p_security_deposit", Types.DECIMAL, securityDeposit)
				.in("p_advance_months", Types.INTEGER, advanceMonths)
				.in("p_amenities", Types.VARCHAR, amenitiesJson).in("p_actor_id", Types.INTEGER, actorId)
				.writeOuts());
	}

	public ProcResult setStatus(int unitId, int statusId, Integer actorId) {
		return executor.execute(ProcCall.of("USP_UNIT_SET_STATUS").in("p_unit_id", Types.INTEGER, unitId)
				.in("p_status_id", Types.INTEGER, statusId).in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult setListed(int unitId, boolean listed, Integer actorId) {
		return executor.execute(ProcCall.of("USP_UNIT_SET_LISTED").in("p_unit_id", Types.INTEGER, unitId)
				.in("p_listed", Types.TINYINT, Db.bit(listed)).in("p_actor_id", Types.INTEGER, actorId)
				.writeOuts());
	}

	public ProcResult delete(int unitId, Integer actorId) {
		return executor.execute(ProcCall.of("USP_UNIT_DELETE").in("p_unit_id", Types.INTEGER, unitId)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult restore(int unitId, Integer actorId) {
		return executor.execute(ProcCall.of("USP_UNIT_RESTORE").in("p_unit_id", Types.INTEGER, unitId)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	// ------------------------------------------------------------ public listing

	public PagedRows<PublicUnitEntity> findPublic(int page, int size, String search, Integer bedrooms,
			BigDecimal maxRent) {
		ProcResult result = executor.execute(ProcCall.of("USP_UNIT_PUBLIC_GET_ALL")
				.in("p_page", Types.INTEGER, page).in("p_size", Types.INTEGER, size)
				.in("p_search", Types.VARCHAR, search).in("p_bedrooms", Types.INTEGER, bedrooms)
				.in("p_max_rent", Types.DECIMAL, maxRent).totalRowsOut().rows(PUBLIC_UNIT));
		return new PagedRows<>(result.rows(), result.totalRows());
	}

	public Optional<PublicUnitEntity> findPublicById(int unitId) {
		List<PublicUnitEntity> rows = executor.execute(
				ProcCall.of("USP_UNIT_PUBLIC_GET_BY_ID").in("p_unit_id", Types.INTEGER, unitId).rows(PUBLIC_UNIT))
				.rows();
		return rows.stream().findFirst();
	}
}
