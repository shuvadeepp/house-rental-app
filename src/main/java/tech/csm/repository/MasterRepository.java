package tech.csm.repository;

import java.sql.Types;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.constants.MasterKey;
import tech.csm.dto.DropdownItem;
import tech.csm.entity.MasterItem;
import tech.csm.util.Db;

/** Calls the generic USP_MASTER_* stored procedures. */
@Repository
public class MasterRepository {

	private static final RowMapper<DropdownItem> DROPDOWN = (rs, i) -> new DropdownItem(Db.integer(rs, "int_id"),
			rs.getString("vch_code"), rs.getString("vch_name"));

	private static final RowMapper<MasterItem> ITEM = (rs, i) -> new MasterItem(Db.integer(rs, "int_id"),
			rs.getString("vch_code"), rs.getString("vch_name"), Db.integer(rs, "int_sort_order"),
			Db.flag(rs, "tny_is_active"), Db.dateTime(rs, "dtm_created_at"), Db.dateTime(rs, "dtm_updated_at"));

	private final ProcedureExecutor executor;

	public MasterRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	public List<DropdownItem> dropdown(MasterKey master) {
		return executor.execute(
				ProcCall.of("USP_MASTER_DROPDOWN").in("p_master", Types.VARCHAR, master.name()).rows(DROPDOWN))
				.rows();
	}

	public PagedRows<MasterItem> findAll(MasterKey master, int page, int size, String search,
			boolean includeInactive) {
		ProcResult result = executor.execute(ProcCall.of("USP_MASTER_GET_ALL")
				.in("p_master", Types.VARCHAR, master.name()).in("p_page", Types.INTEGER, page)
				.in("p_size", Types.INTEGER, size).in("p_search", Types.VARCHAR, search)
				.in("p_include_inactive", Types.TINYINT, Db.bit(includeInactive)).totalRowsOut().rows(ITEM));
		return new PagedRows<>(result.rows(), result.totalRows());
	}

	public Optional<MasterItem> findById(MasterKey master, int id) {
		List<MasterItem> rows = executor.execute(ProcCall.of("USP_MASTER_GET_BY_ID")
				.in("p_master", Types.VARCHAR, master.name()).in("p_id", Types.INTEGER, id).rows(ITEM)).rows();
		return rows.stream().findFirst();
	}

	public ProcResult insert(MasterKey master, String code, String name, Integer sortOrder, Integer actorId) {
		return executor.execute(ProcCall.of("USP_MASTER_INSERT").in("p_master", Types.VARCHAR, master.name())
				.in("p_code", Types.VARCHAR, code).in("p_name", Types.VARCHAR, name)
				.in("p_sort_order", Types.INTEGER, sortOrder).in("p_actor_id", Types.INTEGER, actorId)
				.insertOuts());
	}

	public ProcResult update(MasterKey master, int id, String name, Integer sortOrder, Boolean active,
			Integer actorId) {
		return executor.execute(ProcCall.of("USP_MASTER_UPDATE").in("p_master", Types.VARCHAR, master.name())
				.in("p_id", Types.INTEGER, id).in("p_name", Types.VARCHAR, name)
				.in("p_sort_order", Types.INTEGER, sortOrder).in("p_is_active", Types.TINYINT, Db.bit(active))
				.in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}

	public ProcResult delete(MasterKey master, int id, Integer actorId) {
		return executor.execute(ProcCall.of("USP_MASTER_DELETE").in("p_master", Types.VARCHAR, master.name())
				.in("p_id", Types.INTEGER, id).in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}
}
