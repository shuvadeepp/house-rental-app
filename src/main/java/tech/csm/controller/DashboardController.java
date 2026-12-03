package tech.csm.controller;

import java.time.YearMonth;

import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.DashboardResponse;
import tech.csm.dto.TenantDashboardResponse;
import tech.csm.service.DashboardService;

@RestController
@RequestMapping("/api")
@Tag(name = "Dashboard", description = "Owner dashboard and the tenant's own overview")
public class DashboardController {

	private final DashboardService dashboardService;

	public DashboardController(DashboardService dashboardService) {
		this.dashboardService = dashboardService;
	}

	@GetMapping("/dashboard")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Owner dashboard: units, tenancies, rent (due / collected / overdue), applications, damage, messages, overdue bills, recent applications, upcoming move-outs and a 6-month trend")
	public ResponseEntity<ApiResponse<DashboardResponse>> owner(
			@RequestParam(required = false) @DateTimeFormat(pattern = "yyyy-MM") YearMonth month) {
		return ResponseEntity.ok(ApiResponse.ok(dashboardService.owner(month)));
	}

	@GetMapping("/my/dashboard")
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "The tenant's own overview: tenancy, what is due, next bill, unread messages")
	public ResponseEntity<ApiResponse<TenantDashboardResponse>> tenant(@AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse.ok(dashboardService.tenant(tenant.userId())));
	}
}
