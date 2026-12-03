package tech.csm.controller;

import java.time.LocalDate;

import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import tech.csm.dto.ActivityLogResponse;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.PageResponse;
import tech.csm.service.ActivityLogService;

@RestController
@RequestMapping("/api/activity-logs")
@Tag(name = "Activity log", description = "Audit trail of important actions")
public class ActivityLogController {

	private final ActivityLogService activityLogService;

	public ActivityLogController(ActivityLogService activityLogService) {
		this.activityLogService = activityLogService;
	}

	@GetMapping
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Paged audit log, newest first")
	public ResponseEntity<ApiResponse<PageResponse<ActivityLogResponse>>> list(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "20") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(required = false) String search, @RequestParam(required = false) Integer userId,
			@RequestParam(required = false) String refType,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
		return ResponseEntity.ok(ApiResponse.ok(activityLogService.list(page, size, search, userId, refType, from, to)));
	}
}
