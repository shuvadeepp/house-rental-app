package tech.csm.service;

import java.time.LocalDate;

import tech.csm.dto.ActivityLogResponse;
import tech.csm.dto.PageResponse;

public interface ActivityLogService {

	PageResponse<ActivityLogResponse> list(int page, int size, String search, Integer userId, String refType,
			LocalDate from, LocalDate to);
}
