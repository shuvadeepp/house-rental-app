package tech.csm.controller;

import java.time.LocalDate;

import org.springframework.core.io.Resource;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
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
import tech.csm.dto.ApplicationRequests.AdvancePaymentRequest;
import tech.csm.dto.ApplicationRequests.ApproveRequest;
import tech.csm.dto.ApplicationRequests.RefundRequest;
import tech.csm.dto.ApplicationRequests.RejectRequest;
import tech.csm.dto.ApplicationRequests.ScheduleVisitRequest;
import tech.csm.dto.ApplicationRequests.WithdrawRequest;
import tech.csm.dto.ApplicationResponse;
import tech.csm.dto.ApplicationSummaryResponse;
import tech.csm.dto.ApprovalResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.PageResponse;
import tech.csm.service.ApplicationService;
import tech.csm.service.ApplicationService.StoredFile;

/** Owner / admin screens for rental applications. Admin can read; only the owner can decide. */
@RestController
@RequestMapping("/api/applications")
@Tag(name = "Applications", description = "Review applications, approve or reject, advance and refunds (owner/admin)")
public class ApplicationController {

	private final ApplicationService applicationService;

	public ApplicationController(ApplicationService applicationService) {
		this.applicationService = applicationService;
	}

	@GetMapping
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Paged list. Filters: status, unit, advanceStatus (NOT_PAID, PAID, REFUND_DUE, REFUNDED), dates, text")
	public ResponseEntity<ApiResponse<PageResponse<ApplicationResponse>>> list(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "20") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(required = false) String search, @RequestParam(required = false) Integer statusId,
			@RequestParam(required = false) Integer unitId, @RequestParam(required = false) String advanceStatus,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
		return ResponseEntity.ok(ApiResponse
				.ok(applicationService.list(page, size, search, statusId, unitId, advanceStatus, from, to)));
	}

	@GetMapping("/summary")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Counters for the dashboard cards")
	public ResponseEntity<ApiResponse<ApplicationSummaryResponse>> summary() {
		return ResponseEntity.ok(ApiResponse.ok(applicationService.summary()));
	}

	@GetMapping("/{id}")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "One application with occupants, documents and payments")
	public ResponseEntity<ApiResponse<ApplicationResponse>> get(@PathVariable int id) {
		return ResponseEntity.ok(ApiResponse.ok(applicationService.get(id)));
	}

	@PostMapping("/{id}/visit")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Schedule a visit (status becomes VISIT_SCHEDULED and the applicant is notified)")
	public ResponseEntity<ApiResponse<ApplicationResponse>> scheduleVisit(@PathVariable int id,
			@Valid @RequestBody ScheduleVisitRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Visit scheduled", applicationService.scheduleVisit(id, request, actor)));
	}

	@PostMapping("/{id}/approve")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Approve: needs the advance paid; creates the tenant login (if new) and the tenancy, marks the unit Occupied, rejects the other open applications of the unit")
	public ResponseEntity<ApiResponse<ApprovalResponse>> approve(@PathVariable int id,
			@Valid @RequestBody(required = false) ApproveRequest request, @AuthenticationPrincipal AuthUser actor) {
		ApprovalResponse result = applicationService.approve(id, request == null ? new ApproveRequest(null, null) : request,
				actor);
		return ResponseEntity.ok(ApiResponse.ok(result.message(), result));
	}

	@PostMapping("/{id}/reject")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Reject with a reason. The advance stays until you record the refund")
	public ResponseEntity<ApiResponse<ApplicationResponse>> reject(@PathVariable int id,
			@Valid @RequestBody RejectRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Application rejected", applicationService.reject(id, request, actor)));
	}

	@PostMapping("/{id}/withdraw")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Mark the application as withdrawn (the applicant changed their mind)")
	public ResponseEntity<ApiResponse<ApplicationResponse>> withdraw(@PathVariable int id,
			@Valid @RequestBody(required = false) WithdrawRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Application withdrawn",
				applicationService.withdraw(id, request == null ? new WithdrawRequest(null) : request, actor)));
	}

	@PostMapping("/{id}/advance")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Record an advance received in cash / UPI / bank transfer. The amount is always the locked advance")
	public ResponseEntity<ApiResponse<ApplicationResponse>> recordAdvance(@PathVariable int id,
			@Valid @RequestBody AdvancePaymentRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Advance recorded", applicationService.recordAdvance(id, request, actor)));
	}

	@PostMapping("/{id}/refund")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Record that you refunded the advance of a rejected/withdrawn application by hand")
	public ResponseEntity<ApiResponse<ApplicationResponse>> recordRefund(@PathVariable int id,
			@Valid @RequestBody RefundRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Refund recorded", applicationService.recordRefund(id, request, actor)));
	}

	@GetMapping("/documents/{documentId}/file")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "The applicant's photo / document (owner and admin only)")
	public ResponseEntity<Resource> document(@PathVariable int documentId) {
		StoredFile file = applicationService.document(documentId);
		return ResponseEntity.ok().contentType(MediaType.parseMediaType(file.contentType()))
				.cacheControl(CacheControl.noStore()).header("X-Content-Type-Options", "nosniff")
				.body(file.resource());
	}
}
