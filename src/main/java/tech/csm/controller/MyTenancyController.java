package tech.csm.controller;

import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.TenancyResponse;
import tech.csm.service.TenancyService;

/** The tenant's own tenancy and the MOVE-OUT button. A tenant can never touch anyone else's tenancy. */
@RestController
@RequestMapping("/api/my/tenancy")
@Tag(name = "My tenancy (tenant)", description = "A tenant's own tenancy and the move-out button")
public class MyTenancyController {

	private final TenancyService tenancyService;

	public MyTenancyController(TenancyService tenancyService) {
		this.tenancyService = tenancyService;
	}

	@GetMapping
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "My live tenancy (or my latest ended one): rent, advance, notice and move-out date, inspection result (404 if I have none)")
	public ResponseEntity<ApiResponse<TenancyResponse>> mine(@AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse.ok(tenancyService.mine(tenant.userId())));
	}

	@PostMapping("/move-out")
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "The MOVE-OUT button: notice is given today and the move-out date is today + my advance months. The owner is told. No rent is paid in that period (it comes from the advance)")
	public ResponseEntity<ApiResponse<TenancyResponse>> moveOut(@AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse.ok("Your move-out notice was recorded", tenancyService.tenantMoveOut(tenant)));
	}
}
