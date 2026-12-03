package tech.csm.controller;

import java.util.List;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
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
import tech.csm.constants.MasterKey;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.DropdownItem;
import tech.csm.dto.MasterRequests.CreateMasterRequest;
import tech.csm.dto.MasterRequests.UpdateMasterRequest;
import tech.csm.dto.MasterResponse;
import tech.csm.dto.PageResponse;
import tech.csm.service.MasterService;

/**
 * One controller for all 16 lookup masters. {master} is the kebab-case name,
 * e.g. damage-category, payment-method, unit-status, document-type.
 */
@RestController
@RequestMapping("/api/masters")
@Tag(name = "Masters", description = "Lookup tables and dropdowns")
public class MasterController {

	private final MasterService masterService;

	public MasterController(MasterService masterService) {
		this.masterService = masterService;
	}

	@GetMapping("/{master}/dropdown")
	@Operation(summary = "Active rows for a dropdown (public)")
	public ResponseEntity<ApiResponse<List<DropdownItem>>> dropdown(@PathVariable String master) {
		return ResponseEntity.ok(ApiResponse.ok(masterService.dropdown(MasterKey.fromPath(master))));
	}

	@GetMapping("/{master}")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Paged list for the manage-master screen")
	public ResponseEntity<ApiResponse<PageResponse<MasterResponse>>> list(@PathVariable String master,
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "20") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(required = false) String search,
			@RequestParam(defaultValue = "false") boolean includeInactive) {
		return ResponseEntity.ok(ApiResponse
				.ok(masterService.list(MasterKey.fromPath(master), page, size, search, includeInactive)));
	}

	@GetMapping("/{master}/{id}")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "One master row")
	public ResponseEntity<ApiResponse<MasterResponse>> get(@PathVariable String master, @PathVariable int id) {
		return ResponseEntity.ok(ApiResponse.ok(masterService.get(MasterKey.fromPath(master), id)));
	}

	@PostMapping("/{master}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Add a row (only damage-category and document-type accept new rows)")
	public ResponseEntity<ApiResponse<MasterResponse>> create(@PathVariable String master,
			@Valid @RequestBody CreateMasterRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.status(HttpStatus.CREATED).body(
				ApiResponse.ok("Created", masterService.create(MasterKey.fromPath(master), request, actor)));
	}

	@PutMapping("/{master}/{id}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Rename or re-order a row. The code never changes.")
	public ResponseEntity<ApiResponse<MasterResponse>> update(@PathVariable String master, @PathVariable int id,
			@Valid @RequestBody UpdateMasterRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(
				ApiResponse.ok("Updated", masterService.update(MasterKey.fromPath(master), id, request, actor)));
	}

	@DeleteMapping("/{master}/{id}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Soft delete (only damage-category and document-type)")
	public ResponseEntity<ApiResponse<Void>> delete(@PathVariable String master, @PathVariable int id,
			@AuthenticationPrincipal AuthUser actor) {
		masterService.delete(MasterKey.fromPath(master), id, actor);
		return ResponseEntity.ok(ApiResponse.ok("Deleted"));
	}
}
