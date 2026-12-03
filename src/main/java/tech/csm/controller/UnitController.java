package tech.csm.controller;

import java.util.List;

import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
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
import tech.csm.dto.PageResponse;
import tech.csm.dto.UnitPhotoResponse;
import tech.csm.dto.UnitRequests.CreateUnitRequest;
import tech.csm.dto.UnitRequests.PhotoUpdateRequest;
import tech.csm.dto.UnitRequests.UnitListingRequest;
import tech.csm.dto.UnitRequests.UnitStatusRequest;
import tech.csm.dto.UnitRequests.UpdateUnitRequest;
import tech.csm.dto.UnitResponse;
import tech.csm.entity.UnitOption;
import tech.csm.service.UnitPhotoService;
import tech.csm.service.UnitService;

@RestController
@RequestMapping("/api/units")
@Tag(name = "Units", description = "Rental units, their status, public listing and photos (owner/admin)")
public class UnitController {

	private final UnitService unitService;
	private final UnitPhotoService photoService;

	public UnitController(UnitService unitService, UnitPhotoService photoService) {
		this.unitService = unitService;
		this.photoService = photoService;
	}

	// ------------------------------------------------------------------ units

	@GetMapping
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Paged list of units with filters (floor, status, listed, search)")
	public ResponseEntity<ApiResponse<PageResponse<UnitResponse>>> list(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "20") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(required = false) String search, @RequestParam(required = false) Integer floorId,
			@RequestParam(required = false) Integer statusId, @RequestParam(required = false) Boolean listed,
			@RequestParam(defaultValue = "false") boolean includeInactive) {
		return ResponseEntity.ok(ApiResponse
				.ok(unitService.list(page, size, search, floorId, statusId, listed, includeInactive)));
	}

	@GetMapping("/dropdown")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Active units for a dropdown")
	public ResponseEntity<ApiResponse<List<UnitOption>>> dropdown() {
		return ResponseEntity.ok(ApiResponse.ok(unitService.dropdown()));
	}

	@GetMapping("/{id}")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "One unit, including the live tenant if any")
	public ResponseEntity<ApiResponse<UnitResponse>> get(@PathVariable int id) {
		return ResponseEntity.ok(ApiResponse.ok(unitService.get(id)));
	}

	@PostMapping
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Add a unit (starts Available, not publicly listed)")
	public ResponseEntity<ApiResponse<UnitResponse>> create(@Valid @RequestBody CreateUnitRequest request,
			@AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.status(HttpStatus.CREATED)
				.body(ApiResponse.ok("Unit created", unitService.create(request, actor)));
	}

	@PutMapping("/{id}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Edit unit details (the code never changes)")
	public ResponseEntity<ApiResponse<UnitResponse>> update(@PathVariable int id,
			@Valid @RequestBody UpdateUnitRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Unit updated", unitService.update(id, request, actor)));
	}

	@PatchMapping("/{id}/status")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Enable/disable for rent: 1 Available, 2 Occupied, 3 Not for rent")
	public ResponseEntity<ApiResponse<UnitResponse>> setStatus(@PathVariable int id,
			@Valid @RequestBody UnitStatusRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Status updated", unitService.setStatus(id, request.statusId(), actor)));
	}

	@PatchMapping("/{id}/listing")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Show or hide the unit on the public site (only an Available unit can be listed)")
	public ResponseEntity<ApiResponse<UnitResponse>> setListing(@PathVariable int id,
			@Valid @RequestBody UnitListingRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Listing updated", unitService.setListed(id, request.listed(), actor)));
	}

	@DeleteMapping("/{id}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Soft delete (blocked while a tenancy or an open application exists)")
	public ResponseEntity<ApiResponse<Void>> delete(@PathVariable int id, @AuthenticationPrincipal AuthUser actor) {
		unitService.delete(id, actor);
		return ResponseEntity.ok(ApiResponse.ok("Unit deleted"));
	}

	@PostMapping("/{id}/restore")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Bring back a deleted unit (it comes back unlisted)")
	public ResponseEntity<ApiResponse<UnitResponse>> restore(@PathVariable int id,
			@AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Unit restored", unitService.restore(id, actor)));
	}

	// ----------------------------------------------------------------- photos

	@GetMapping("/{id}/photos")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Photos of a unit, cover first")
	public ResponseEntity<ApiResponse<List<UnitPhotoResponse>>> photos(@PathVariable int id) {
		return ResponseEntity.ok(ApiResponse.ok(photoService.list(id)));
	}

	@PostMapping(path = "/{id}/photos", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Upload 1 to 10 images (jpg, png, webp; max 5 MB each; max 15 per unit). Form field name: files")
	public ResponseEntity<ApiResponse<List<UnitPhotoResponse>>> upload(@PathVariable int id,
			@RequestPart("files") List<MultipartFile> files, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.status(HttpStatus.CREATED)
				.body(ApiResponse.ok("Photos uploaded", photoService.upload(id, files, actor)));
	}

	@PutMapping("/photos/{photoId}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Change a photo's caption or sort order")
	public ResponseEntity<ApiResponse<UnitPhotoResponse>> updatePhoto(@PathVariable int photoId,
			@Valid @RequestBody PhotoUpdateRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Photo updated", photoService.update(photoId, request, actor)));
	}

	@PatchMapping("/photos/{photoId}/cover")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Make this photo the cover photo of its unit")
	public ResponseEntity<ApiResponse<UnitPhotoResponse>> setCover(@PathVariable int photoId,
			@AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Cover photo set", photoService.setCover(photoId, actor)));
	}

	@DeleteMapping("/photos/{photoId}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Remove a photo (soft delete; the next photo becomes the cover if needed)")
	public ResponseEntity<ApiResponse<Void>> deletePhoto(@PathVariable int photoId,
			@AuthenticationPrincipal AuthUser actor) {
		photoService.delete(photoId, actor);
		return ResponseEntity.ok(ApiResponse.ok("Photo removed"));
	}
}
