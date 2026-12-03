package tech.csm.repository;

import java.sql.Types;
import java.util.List;
import java.util.Optional;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

import tech.csm.entity.Setting;
import tech.csm.util.Db;

/** Calls the USP_SETTING_* stored procedures. */
@Repository
public class SettingRepository {

	private static final RowMapper<Setting> SETTING = (rs, i) -> new Setting(Db.integer(rs, "int_setting_id"),
			rs.getString("vch_key"), rs.getString("txt_value"), rs.getString("vch_description"),
			Db.dateTime(rs, "dtm_updated_at"));

	/** The public subset only has key and value. */
	private static final RowMapper<Setting> PUBLIC_SETTING = (rs, i) -> new Setting(null, rs.getString("vch_key"),
			rs.getString("txt_value"), null, null);

	private final ProcedureExecutor executor;

	public SettingRepository(ProcedureExecutor executor) {
		this.executor = executor;
	}

	public List<Setting> findAll() {
		return executor.execute(ProcCall.of("USP_SETTING_GET_ALL").rows(SETTING)).rows();
	}

	public Optional<Setting> findByKey(String key) {
		List<Setting> rows = executor
				.execute(ProcCall.of("USP_SETTING_GET_BY_KEY").in("p_key", Types.VARCHAR, key).rows(SETTING)).rows();
		return rows.stream().findFirst();
	}

	public List<Setting> findPublic() {
		return executor.execute(ProcCall.of("USP_SETTING_GET_PUBLIC").rows(PUBLIC_SETTING)).rows();
	}

	public ProcResult update(String key, String value, Integer actorId) {
		return executor.execute(ProcCall.of("USP_SETTING_UPDATE").in("p_key", Types.VARCHAR, key)
				.in("p_value", Types.VARCHAR, value).in("p_actor_id", Types.INTEGER, actorId).writeOuts());
	}
}
