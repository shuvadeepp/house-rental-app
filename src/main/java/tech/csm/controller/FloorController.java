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
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.FloorRequests.CreateFloorRequest;
import tech.csm.dto.FloorRequests.UpdateFloorRequest;
import tech.csm.dto.FloorResponse;
import tech.csm.dto.PageResponse;
import tech.csm.entity.FloorOption;
import tech.csm.service.FloorService;

@RestController
@RequestMapping("/api/floors")
@Tag(name = "Floors", description = "Floors of the house")
public class FloorController {

	private final FloorService floorService;

	public FloorController(FloorService floorService) {
		this.floorService = floorService;
	}

	@GetMapping("/dropdown")
	@Operation(summary = "Active floors for a dropdown (public)")
	public ResponseEntity<ApiResponse<List<FloorOption>>> dropdown() {
		return ResponseEntity.ok(ApiResponse.ok(floorService.dropdown()));
	}

	@GetMapping
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Paged list of floors")
	public ResponseEntity<ApiResponse<PageResponse<FloorResponse>>> list(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "20") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(required = false) String search,
			@RequestParam(defaultValue = "false") boolean includeInactive) {
		return ResponseEntity.ok(ApiResponse.ok(floorService.list(page, size, search, includeInactive)));
	}

	@GetMapping("/{id}")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "One floor")
	public ResponseEntity<ApiResponse<FloorResponse>> get(@PathVariable int id) {
		return ResponseEntity.ok(ApiResponse.ok(floorService.get(id)));
	}

	@PostMapping
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Add a floor")
	public ResponseEntity<ApiResponse<FloorResponse>> create(@Valid @RequestBody CreateFloorRequest request,
			@AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.status(HttpStatus.CREATED)
				.body(ApiResponse.ok("Floor created", floorService.create(request, actor)));
	}

	@PutMapping("/{id}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Edit a floor")
	public ResponseEntity<ApiResponse<FloorResponse>> update(@PathVariable int id,
			@Valid @RequestBody UpdateFloorRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Floor updated", floorService.update(id, request, actor)));
	}

	@DeleteMapping("/{id}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Soft delete a floor that has no active units")
	public ResponseEntity<ApiResponse<Void>> delete(@PathVariable int id, @AuthenticationPrincipal AuthUser actor) {
		floorService.delete(id, actor);
		return ResponseEntity.ok(ApiResponse.ok("Floor deleted"));
	}
}
