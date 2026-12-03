package tech.csm.repository;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

import org.springframework.jdbc.core.RowMapper;
import org.springframework.jdbc.core.SqlOutParameter;
import org.springframework.jdbc.core.SqlParameter;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;

/**
 * Describes ONE stored-procedure call: its name, its parameters in the exact
 * order of the procedure signature, the values, and the row mappers for the
 * result sets it returns. There is no SQL text anywhere in here.
 */
public final class ProcCall {

	/** Result-set key used by {@link #rows(RowMapper)}. */
	public static final String ROWS = "rows";
	public static final String P_STATUS_CODE = "p_status_code";
	public static final String P_MESSAGE = "p_message";
	public static final String P_NEW_ID = "p_new_id";
	public static final String P_TOTAL_ROWS = "p_total_rows";

	private final String name;
	private final List<SqlParameter> declared = new ArrayList<>();
	private final MapSqlParameterSource values = new MapSqlParameterSource();
	private final Map<String, RowMapper<?>> resultSets = new LinkedHashMap<>();

	private ProcCall(String name) {
		this.name = name;
	}

	public static ProcCall of(String procedureName) {
		return new ProcCall(procedureName);
	}

	/** Adds the next IN parameter. A null value is passed as SQL NULL. */
	public ProcCall in(String parameter, int sqlType, Object value) {
		declared.add(new SqlParameter(parameter, sqlType));
		values.addValue(parameter, value, sqlType);
		return this;
	}

	public ProcCall out(String parameter, int sqlType) {
		declared.add(new SqlOutParameter(parameter, sqlType));
		return this;
	}

	/** Appends OUT p_status_code, OUT p_message (every write procedure). */
	public ProcCall writeOuts() {
		out(P_STATUS_CODE, java.sql.Types.INTEGER);
		out(P_MESSAGE, java.sql.Types.VARCHAR);
		return this;
	}

	/** Appends OUT p_status_code, OUT p_message, OUT p_new_id (insert procedures, INT id). */
	public ProcCall insertOuts() {
		writeOuts();
		out(P_NEW_ID, java.sql.Types.INTEGER);
		return this;
	}

	/** Appends OUT p_total_rows (paginated procedures). */
	public ProcCall totalRowsOut() {
		out(P_TOTAL_ROWS, java.sql.Types.INTEGER);
		return this;
	}

	/** Declares the result set returned by the procedure under the key {@link #ROWS}. */
	public ProcCall rows(RowMapper<?> mapper) {
		resultSets.put(ROWS, mapper);
		return this;
	}

	String name() {
		return name;
	}

	List<SqlParameter> declared() {
		return declared;
	}

	MapSqlParameterSource values() {
		return values;
	}

	Map<String, RowMapper<?>> resultSets() {
		return resultSets;
	}
}
