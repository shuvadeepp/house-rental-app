package tech.csm.repository;

import java.sql.Types;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.UnitPhotoEntity;
import tech.csm.util.Db;

/** Calls the USP_UNIT_PHOTO_* stored procedures. */
@Repository
public class UnitPhotoRepository {

	/** Used by the list procedure, which does not return the "public" flag. */
	private static final RowMapper<UnitPhotoEntity> PHOTO = (rs, i) -> new UnitPhotoEntity(
			Db.integer(rs, "int_unit_photo_id"), Db.integer(rs, "int_unit_id"), rs.getString("vch_file_path"),
			rs.getString("vch_caption"), Db.integer(rs, "int_sort_order"), Db.flag(rs, "tny_is_cover"),
			Db.dateTime(rs, "dtm_created_at"), false);

	/** Used by the by-id procedure, which also says whether the unit is publicly visible. */
	private static final RowMapper<UnitPhotoEntity> PHOTO_WITH_VISIBILITY = (rs, i) -> new UnitPhotoEntity(
			Db.integer(rs, "int_unit_photo_id"), Db.integer(rs, "int_unit_id"), rs.getString("vch_file_path"),
			rs.getString("vch_caption"), Db.integer(rs, "int_sort_order"), Db.flag(rs, "tny_is_cover"),
			Db.dateTime(rs, "dtm_created_at"), Db.flag(rs, "tny_is_public"));

	private final ProcedureExecutor executor;

	public UnitPhotoRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	public List<UnitPhotoEntity> findByUnit(int unitId) {
		return executor.execute(
				ProcCall.of("USP_UNIT_PHOTO_GET_BY_UNIT").in("p_unit_id", Types.INTEGER, unitId).rows(PHOTO))
				.rows();
	}

	public Optional<UnitPhotoEntity> findById(int photoId) {
		List<UnitPhotoEntity> rows = executor.execute(ProcCall.of("USP_UNIT_PHOTO_GET_BY_ID")
				.in("p_photo_id", Types.INTEGER, photoId).rows(PHOTO_WITH_VISIBILITY)).rows();
		return rows.stream().findFirst();
	}

	public ProcResult insert(int unitId, String filePath, String caption, Integer actorId) {
		return executor.execute(ProcCall.of("USP_UNIT_PHOTO_INSERT").in("p_unit_id", Types.INTEGER, unitId)
				.in("p_file_path", Types.VARCHAR, filePath).in("p_caption", Types.VARCHAR, caption)
				.in("p_actor_id", Types.INTEGER, actorId).insertOuts());
	}

	public ProcResult update(int photoId, String caption, Integer sortOrder, Integer actorId) {
		return executor.execute(ProcCall.of("USP_UNIT_PHOTO_UPDATE").in("p_photo_id", Types.INTEGER, photoId)
				.in("p_caption", Types.VARCHAR, caption).in("p_sort_order", Types.INTEGER, sortOrder)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult setCover(int photoId, Integer actorId) {
		return executor.execute(ProcCall.of("USP_UNIT_PHOTO_SET_COVER").in("p_photo_id", Types.INTEGER, photoId)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult delete(int photoId, Integer actorId) {
		return executor.execute(ProcCall.of("USP_UNIT_PHOTO_DELETE").in("p_photo_id", Types.INTEGER, photoId)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}
}
