package tech.csm.controller;

import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.EndTenanciesResponse;
import tech.csm.dto.PageResponse;
import tech.csm.dto.TenancyRequests.ChangeMoveOutRequest;
import tech.csm.dto.TenancyRequests.InspectionRequest;
import tech.csm.dto.TenancyRequests.OwnerNoticeRequest;
import tech.csm.dto.TenancyRequests.RefundRequest;
import tech.csm.dto.TenancyResponse;
import tech.csm.service.TenancyService;

@RestController
@RequestMapping("/api/tenancies")
@Tag(name = "Tenancies", description = "Tenancies, move-out notice, room inspection, ending a tenancy and the advance refund (owner/admin)")
public class TenancyController {

	private final TenancyService tenancyService;

	public TenancyController(TenancyService tenancyService) {
		this.tenancyService = tenancyService;
	}

	@GetMapping
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Paged list, live tenancies first. status: ACTIVE, NOTICE_GIVEN, ENDED. inspection: PENDING (notice given or ended, room not checked yet) or DONE")
	public ResponseEntity<ApiResponse<PageResponse<TenancyResponse>>> list(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "20") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(required = false) String search, @RequestParam(required = false) String status,
			@RequestParam(required = false) Integer unitId, @RequestParam(required = false) String inspection) {
		return ResponseEntity
				.ok(ApiResponse.ok(tenancyService.list(page, size, search, status, unitId, inspection, null)));
	}

	@GetMapping("/{id}")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "One tenancy: terms, notice and move-out date, advance position, room inspection and what is still owed")
	public ResponseEntity<ApiResponse<TenancyResponse>> get(@PathVariable int id) {
		return ResponseEntity.ok(ApiResponse.ok(tenancyService.get(id, null)));
	}

	@PostMapping("/{id}/move-out")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Give notice for a tenant (the tenant has his own button). Leave moveOutDate out for today + the advance months; the tenant is told")
	public ResponseEntity<ApiResponse<TenancyResponse>> moveOut(@PathVariable int id,
			@Valid @RequestBody(required = false) OwnerNoticeRequest request, @AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.ok(ApiResponse.ok("Notice recorded", tenancyService.ownerMoveOut(id, request, owner)));
	}

	@PutMapping("/{id}/move-out-date")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Change the move-out date of a tenancy that gave notice. A reason is required; the tenant is told. Bills already created are not recalculated")
	public ResponseEntity<ApiResponse<TenancyResponse>> changeMoveOut(@PathVariable int id,
			@Valid @RequestBody ChangeMoveOutRequest request, @AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.ok(ApiResponse.ok("Move-out date changed", tenancyService.changeMoveOut(id, request, owner)));
	}

	@PostMapping("/{id}/inspection")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Record the manual room inspection: clear, or damage found (notes required). Damage is billed separately, never with rent. Can be recorded again to correct it")
	public ResponseEntity<ApiResponse<TenancyResponse>> inspection(@PathVariable int id,
			@Valid @RequestBody InspectionRequest request, @AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.ok(ApiResponse.ok("Inspection recorded", tenancyService.recordInspection(id, request, owner)));
	}

	@PostMapping("/{id}/end")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "End a tenancy whose move-out date has come: it becomes ENDED and the unit goes back to AVAILABLE (not listed again automatically)")
	public ResponseEntity<ApiResponse<TenancyResponse>> end(@PathVariable int id,
			@AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.ok(ApiResponse.ok("Tenancy ended", tenancyService.endNow(id, owner)));
	}

	@PostMapping("/{id}/refund")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Record a refund of the unused advance (only after the tenancy ended; never more than advance.left). methodId: 1 UPI, 4 Cash, 5 Bank transfer, 7 Other")
	public ResponseEntity<ApiResponse<TenancyResponse>> refund(@PathVariable int id,
			@Valid @RequestBody RefundRequest request, @AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.ok(ApiResponse.ok("Refund recorded", tenancyService.refundAdvance(id, request, owner)));
	}

	@PostMapping("/jobs/end-due")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Run the nightly 'end finished tenancies' job now (move-out date yesterday or earlier). Safe to repeat")
	public ResponseEntity<ApiResponse<EndTenanciesResponse>> endDue() {
		EndTenanciesResponse result = tenancyService.endDueTenancies();
		return ResponseEntity.ok(ApiResponse.ok(result.ended() + " tenancy(ies) ended", result));
	}
}
