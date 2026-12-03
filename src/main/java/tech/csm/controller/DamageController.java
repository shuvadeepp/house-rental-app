package tech.csm.controller;

import java.util.List;

import org.springframework.http.HttpStatus;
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
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.DamageRequests.DecisionRequest;
import tech.csm.dto.DamageRequests.OwnerReportRequest;
import tech.csm.dto.DamageRequests.RejectRequest;
import tech.csm.dto.DamageRequests.StatusRequest;
import tech.csm.dto.DamageResponse;
import tech.csm.dto.PageResponse;
import tech.csm.service.DamageService;
import tech.csm.service.DamageService.Outcome;

@RestController
@RequestMapping("/api/damage-requests")
@Tag(name = "Damage requests", description = "Reported issues and damage: owner decision, repair progress and the separate damage bill (owner/admin)")
public class DamageController {

	private final DamageService damageService;

	public DamageController(DamageService damageService) {
		this.damageService = damageService;
	}

	@GetMapping
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Paged list, newest first. status: SUBMITTED, UNDER_REVIEW, APPROVED, REJECTED, IN_PROGRESS, RESOLVED, CLOSED. severity: MAJOR or MINOR")
	public ResponseEntity<ApiResponse<PageResponse<DamageResponse>>> list(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "20") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(required = false) String search, @RequestParam(required = false) String status,
			@RequestParam(required = false) String severity, @RequestParam(required = false) Integer categoryId,
			@RequestParam(required = false) Integer tenancyId, @RequestParam(required = false) Integer unitId) {
		return ResponseEntity.ok(ApiResponse
				.ok(damageService.list(page, size, search, status, severity, categoryId, tenancyId, unitId, null)));
	}

	@GetMapping("/{id}")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "One request with its photos, history, the owner's decision and the damage bill")
	public ResponseEntity<ApiResponse<DamageResponse>> get(@PathVariable int id) {
		return ResponseEntity.ok(ApiResponse.ok(damageService.get(id, null)));
	}

	@PostMapping
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Raise a request for a tenancy, e.g. after the room inspection (an ended tenancy is fine). It starts UNDER_REVIEW. Add photos with POST /{id}/photos")
	public ResponseEntity<ApiResponse<DamageResponse>> raise(@Valid @RequestBody OwnerReportRequest request,
			@AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.status(HttpStatus.CREATED)
				.body(ApiResponse.ok("Damage request created", damageService.raise(request, owner)));
	}

	@PostMapping(path = "/{id}/photos", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Add 1 to 10 images (jpg, png, webp; max 5 MB each; 10 per request; never deleted). Form field: files. stage: REPORT, INSPECTION (default) or RESOLUTION")
	public ResponseEntity<ApiResponse<DamageResponse>> photos(@PathVariable int id,
			@RequestPart("files") List<MultipartFile> files, @RequestParam(required = false) String stage,
			@AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.status(HttpStatus.CREATED)
				.body(ApiResponse.ok("Photos added", damageService.addPhotos(id, files, stage, owner)));
	}

	@PostMapping("/{id}/decision")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "The owner's decision, once. MINOR: the tenant pays everything unless tenantSharePercent is given. MAJOR: tenantSharePercent (0 to 100, e.g. 50 or 80 or 100) is required. Creates the separate damage bill for the tenant's share")
	public ResponseEntity<ApiResponse<DamageResponse>> decide(@PathVariable int id,
			@Valid @RequestBody DecisionRequest request, @AuthenticationPrincipal AuthUser owner) {
		Outcome outcome = damageService.decide(id, request, owner);
		return ResponseEntity.ok(ApiResponse.ok(outcome.message(), outcome.request()));
	}

	@PostMapping("/{id}/reject")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Reject a request that is not accepted. Nothing is billed; the tenant is told")
	public ResponseEntity<ApiResponse<DamageResponse>> reject(@PathVariable int id,
			@Valid @RequestBody RejectRequest request, @AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.ok(ApiResponse.ok("Request rejected", damageService.reject(id, request, owner)));
	}

	@PostMapping("/{id}/status")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Move the request along: SUBMITTED to UNDER_REVIEW, APPROVED to IN_PROGRESS, APPROVED/IN_PROGRESS to RESOLVED, RESOLVED/REJECTED to CLOSED")
	public ResponseEntity<ApiResponse<DamageResponse>> status(@PathVariable int id,
			@Valid @RequestBody StatusRequest request, @AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.ok(ApiResponse.ok("Status updated", damageService.changeStatus(id, request, owner)));
	}

	@PostMapping("/{id}/bill")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Create the damage bill of an approved request again if it failed (response field bill.pending was true). Safe to repeat: a billed request answers 409")
	public ResponseEntity<ApiResponse<DamageResponse>> bill(@PathVariable int id,
			@AuthenticationPrincipal AuthUser owner) {
		Outcome outcome = damageService.createBill(id, owner);
		return ResponseEntity.ok(ApiResponse.ok(outcome.message(), outcome.request()));
	}
}
