package tech.csm.repository;

import java.sql.SQLException;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.SqlParameter;
import org.springframework.jdbc.core.simple.SimpleJdbcCall;
import org.springframework.stereotype.Component;

import tech.csm.exception.ProcedureException;
import tech.csm.exception.ValidationException;

/**
 * The only class that talks to JDBC. It runs stored procedures through
 * {@link SimpleJdbcCall} with explicitly declared parameters (so Spring never
 * has to read procedure metadata) and caches one compiled call per procedure.
 */
@Component
public class ProcedureExecutor {

	private final JdbcTemplate jdbcTemplate;
	private final Map<String, SimpleJdbcCall> calls = new ConcurrentHashMap<>();

	public ProcedureExecutor(JdbcTemplate jdbcTemplate) {
		this.jdbcTemplate = jdbcTemplate;
	}

	public ProcResult execute(ProcCall call) {
		try {
			SimpleJdbcCall jdbcCall = calls.computeIfAbsent(call.name(), name -> compile(call));
			Map<String, Object> out = jdbcCall.execute(call.values());
			return new ProcResult(out);
		} catch (DataAccessException ex) {
			SQLException sql = findSqlException(ex);
			// Read procedures reject bad input with SIGNAL SQLSTATE '45000'.
			if (sql != null && "45000".equals(sql.getSQLState())) {
				throw new ValidationException(sql.getMessage());
			}
			throw new ProcedureException("Call to " + call.name() + " failed: " + ex.getMostSpecificCause().getMessage(),
					ex);
		}
	}

	private SimpleJdbcCall compile(ProcCall call) {
		SimpleJdbcCall jdbcCall = new SimpleJdbcCall(jdbcTemplate).withProcedureName(call.name())
				.withoutProcedureColumnMetaDataAccess()
				.declareParameters(call.declared().toArray(new SqlParameter[0]));
		call.resultSets().forEach(jdbcCall::returningResultSet);
		return jdbcCall;
	}

	private static SQLException findSqlException(Throwable ex) {
		Throwable current = ex;
		while (current != null) {
			if (current instanceof SQLException sql) {
				return sql;
			}
			current = current.getCause();
		}
		return null;
	}
}
