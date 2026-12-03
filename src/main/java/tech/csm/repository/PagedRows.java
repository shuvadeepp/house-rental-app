package tech.csm.repository;

import java.util.List;

/** One page of rows plus the total row count reported by the procedure. */
public record PagedRows<T>(List<T> rows, long totalRows) {
}
