package tech.csm.repository;

import java.sql.Types;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.Floor;
import tech.csm.entity.FloorOption;
import tech.csm.util.Db;

/** Calls the USP_FLOOR_* stored procedures. */
@Repository
public class FloorRepository {

	private static final RowMapper<FloorOption> OPTION = (rs, i) -> new FloorOption(Db.integer(rs, "int_floor_id"),
			rs.getString("vch_name"), Db.flag(rs, "tny_is_owner_occupied"));

	private static final RowMapper<Floor> FLOOR = (rs, i) -> new Floor(Db.integer(rs, "int_floor_id"),
			rs.getString("vch_name"), Db.integer(rs, "int_sort_order"), Db.flag(rs, "tny_is_owner_occupied"),
			Db.flag(rs, "tny_is_active"), Db.integer(rs, "int_unit_count"), Db.dateTime(rs, "dtm_created_at"),
			Db.dateTime(rs, "dtm_updated_at"));

	private final ProcedureExecutor executor;

	public FloorRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	public List<FloorOption> dropdown() {
		return executor.execute(ProcCall.of("USP_FLOOR_DROPDOWN").rows(OPTION)).rows();
	}

	public PagedRows<Floor> findAll(int page, int size, String search, boolean includeInactive) {
		ProcResult result = executor.execute(ProcCall.of("USP_FLOOR_GET_ALL").in("p_page", Types.INTEGER, page)
				.in("p_size", Types.INTEGER, size).in("p_search", Types.VARCHAR, search)
				.in("p_include_inactive", Types.TINYINT, Db.bit(includeInactive)).totalRowsOut().rows(FLOOR));
		return new PagedRows<>(result.rows(), result.totalRows());
	}

	public Optional<Floor> findById(int floorId) {
		List<Floor> rows = executor
				.execute(ProcCall.of("USP_FLOOR_GET_BY_ID").in("p_floor_id", Types.INTEGER, floorId).rows(FLOOR))
				.rows();
		return rows.stream().findFirst();
	}

	public ProcResult insert(String name, Integer sortOrder, Boolean ownerOccupied, Integer actorId) {
		return executor.execute(ProcCall.of("USP_FLOOR_INSERT").in("p_name", Types.VARCHAR, name)
				.in("p_sort_order", Types.INTEGER, sortOrder)
				.in("p_owner_occupied", Types.TINYINT, Db.bit(ownerOccupied))
				.in("p_actor_id", Types.INTEGER, actorId).insertOuts());
	}

	public ProcResult update(int floorId, String name, Integer sortOrder, Boolean ownerOccupied, Boolean active,
			Integer actorId) {
		return executor.execute(ProcCall.of("USP_FLOOR_UPDATE").in("p_floor_id", Types.INTEGER, floorId)
				.in("p_name", Types.VARCHAR, name).in("p_sort_order", Types.INTEGER, sortOrder)
				.in("p_owner_occupied", Types.TINYINT, Db.bit(ownerOccupied))
				.in("p_is_active", Types.TINYINT, Db.bit(active)).in("p_actor_id", Types.INTEGER, actorId)
				.writeOuts());
	}

	public ProcResult delete(int floorId, Integer actorId) {
		return executor.execute(ProcCall.of("USP_FLOOR_DELETE").in("p_floor_id", Types.INTEGER, floorId)
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}
}
