package tech.csm.repository;

import java.util.Collections;
import java.util.List;
import java.util.Map;

import tech.csm.constants.ProcStatus;
import tech.csm.exception.BusinessRuleException;
import tech.csm.exception.ProcedureException;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.exception.ValidationException;

/** Everything a procedure returned: its OUT parameters and its result sets. */
public final class ProcResult {

	private final Map<String, Object> raw;

	ProcResult(Map<String, Object> raw) {
		this.raw = raw;
	}

	/** OUT p_status_code. Read-only procedures have none and count as success. */
	public int statusCode() {
		Object value = raw.get(ProcCall.P_STATUS_CODE);
		return value instanceof Number n ? n.intValue() : ProcStatus.SUCCESS;
	}

	public String message() {
		Object value = raw.get(ProcCall.P_MESSAGE);
		return value == null ? "" : value.toString();
	}

	public boolean isSuccess() {
		return statusCode() == ProcStatus.SUCCESS;
	}

	public Integer newId() {
		Object value = raw.get(ProcCall.P_NEW_ID);
		return value instanceof Number n ? n.intValue() : null;
	}

	public Integer intOut(String name) {
		Object value = raw.get(name);
		return value instanceof Number n ? n.intValue() : null;
	}

	public java.math.BigDecimal decimalOut(String name) {
		Object value = raw.get(name);
		return value instanceof java.math.BigDecimal d ? d : (value instanceof Number n ? java.math.BigDecimal.valueOf(n.doubleValue()) : null);
	}

	public String stringOut(String name) {
		Object value = raw.get(name);
		return value == null ? null : value.toString();
	}

	public long totalRows() {
		Integer total = intOut(ProcCall.P_TOTAL_ROWS);
		return total == null ? 0 : total;
	}

	@SuppressWarnings("unchecked")
	public <T> List<T> rows() {
		Object value = raw.get(ProcCall.ROWS);
		return value == null ? Collections.emptyList() : (List<T>) value;
	}

	/** Maps p_status_code to an HTTP-aware exception, or returns this when the status is 0. */
	public ProcResult orThrow() {
		switch (statusCode()) {
		case ProcStatus.SUCCESS:
			return this;
		case ProcStatus.VALIDATION:
			throw new ValidationException(message());
		case ProcStatus.NOT_FOUND:
			throw new ResourceNotFoundException(message());
		case ProcStatus.BUSINESS_RULE:
			throw new BusinessRuleException(message());
		default:
			throw new ProcedureException(message());
		}
	}
}
