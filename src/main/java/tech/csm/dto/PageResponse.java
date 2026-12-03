package tech.csm.dto;

import java.util.List;
import java.util.function.Function;

/** One page of a paginated list. {@code page} is 1-based. */
public record PageResponse<T>(List<T> items, int page, int size, long totalRows, int totalPages) {

	public static <T> PageResponse<T> of(List<T> items, int page, int size, long totalRows) {
		int pages = size <= 0 ? 0 : (int) Math.ceil((double) totalRows / size);
		return new PageResponse<>(items, page, size, totalRows, pages);
	}

	public <R> PageResponse<R> map(Function<T, R> mapper) {
		return new PageResponse<>(items.stream().map(mapper).toList(), page, size, totalRows, totalPages);
	}
}
