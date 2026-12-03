package tech.csm.util;

import java.math.BigDecimal;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.LocalDate;
import java.time.LocalDateTime;

/** Null-safe ResultSet readers used by the repository row mappers. */
public final class Db {

	private Db() {
	}

	/** Boolean to the 1/0 a TINYINT procedure parameter expects; null stays null. */
	public static Integer bit(Boolean value) {
		return value == null ? null : (value ? 1 : 0);
	}

	public static Integer integer(ResultSet rs, String column) throws SQLException {
		int value = rs.getInt(column);
		return rs.wasNull() ? null : value;
	}

	public static Long bigint(ResultSet rs, String column) throws SQLException {
		long value = rs.getLong(column);
		return rs.wasNull() ? null : value;
	}

	/** Reads a TINYINT(1) flag column. NULL counts as false. */
	public static boolean flag(ResultSet rs, String column) throws SQLException {
		return rs.getInt(column) == 1;
	}

	public static BigDecimal decimal(ResultSet rs, String column) throws SQLException {
		return rs.getBigDecimal(column);
	}

	public static LocalDateTime dateTime(ResultSet rs, String column) throws SQLException {
		Timestamp value = rs.getTimestamp(column);
		return value == null ? null : value.toLocalDateTime();
	}

	public static LocalDate date(ResultSet rs, String column) throws SQLException {
		java.sql.Date value = rs.getDate(column);
		return value == null ? null : value.toLocalDate();
	}
}
