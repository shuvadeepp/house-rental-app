package tech.csm.service.impl;

import java.time.LocalDate;

import org.springframework.stereotype.Service;

import tech.csm.dto.ActivityLogResponse;
import tech.csm.dto.PageResponse;
import tech.csm.entity.ActivityLog;
import tech.csm.exception.ValidationException;
import tech.csm.repository.ActivityLogRepository;
import tech.csm.repository.PagedRows;
import tech.csm.service.ActivityLogService;

@Service
public class ActivityLogServiceImpl implements ActivityLogService {

	private final ActivityLogRepository activityLogRepository;

	public ActivityLogServiceImpl(ActivityLogRepository activityLogRepository) {
		this.activityLogRepository = activityLogRepository;
	}

	@Override
	public PageResponse<ActivityLogResponse> list(int page, int size, String search, Integer userId, String refType,
			LocalDate from, LocalDate to) {
		if (from != null && to != null && from.isAfter(to)) {
			throw new ValidationException("'from' date cannot be after 'to' date");
		}
		PagedRows<ActivityLog> rows = activityLogRepository.findAll(page, size, blankToNull(search), userId,
				blankToNull(refType), from, to);
		return PageResponse.of(rows.rows().stream().map(ActivityLogResponse::from).toList(), page, size,
				rows.totalRows());
	}

	private static String blankToNull(String value) {
		return value == null || value.isBlank() ? null : value.trim();
	}
}
