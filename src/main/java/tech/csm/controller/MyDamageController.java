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
import tech.csm.dto.DamageRequests.TenantReportRequest;
import tech.csm.dto.DamageResponse;
import tech.csm.dto.PageResponse;
import tech.csm.service.DamageService;

/** The tenant's own damage requests. A tenant can never see or touch anyone else's. */
@RestController
@RequestMapping("/api/my/damage-requests")
@Tag(name = "My repairs (tenant)", description = "A tenant reports an issue with photos and follows what the owner decides")
public class MyDamageController {

	private final DamageService damageService;

	public MyDamageController(DamageService damageService) {
		this.damageService = damageService;
	}

	@GetMapping
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "My requests, newest first. status: SUBMITTED, UNDER_REVIEW, APPROVED, REJECTED, IN_PROGRESS, RESOLVED, CLOSED")
	public ResponseEntity<ApiResponse<PageResponse<DamageResponse>>> list(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "20") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(required = false) String status, @AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse
				.ok(damageService.list(page, size, null, status, null, null, null, null, tenant.userId())));
	}

	@GetMapping("/{id}")
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "One of my requests with photos, history, the owner's decision and my damage bill (404 if it is not mine)")
	public ResponseEntity<ApiResponse<DamageResponse>> get(@PathVariable int id,
			@AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse.ok(damageService.get(id, tenant.userId())));
	}

	@PostMapping
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "Report an issue in my home. The owner is told. Add photos next with POST /{id}/photos")
	public ResponseEntity<ApiResponse<DamageResponse>> report(@Valid @RequestBody TenantReportRequest request,
			@AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.status(HttpStatus.CREATED)
				.body(ApiResponse.ok("Your request was sent to the owner", damageService.report(request, tenant)));
	}

	@PostMapping(path = "/{id}/photos", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "Add 1 to 10 images to my request (jpg, png, webp; max 5 MB each; 10 per request) until the owner decides. Form field: files")
	public ResponseEntity<ApiResponse<DamageResponse>> photos(@PathVariable int id,
			@RequestPart("files") List<MultipartFile> files, @AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.status(HttpStatus.CREATED)
				.body(ApiResponse.ok("Photos added", damageService.addPhotos(id, files, "REPORT", tenant)));
	}
}
