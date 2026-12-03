package tech.csm.controller;

import java.math.BigDecimal;

import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Positive;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.PageResponse;
import tech.csm.dto.PublicUnitResponse;
import tech.csm.service.UnitService;

/** The public site: no login. Only Available, listed units are ever returned. */
@RestController
@RequestMapping("/api/public/units")
@Tag(name = "Public listing", description = "Available units and their photos, open to everyone")
public class PublicUnitController {

	private final UnitService unitService;

	public PublicUnitController(UnitService unitService) {
		this.unitService = unitService;
	}

	@GetMapping
	@Operation(summary = "Available, listed units (paged; filter by text, bedrooms, maximum rent)")
	public ResponseEntity<ApiResponse<PageResponse<PublicUnitResponse>>> list(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "12") @Min(value = 1, message = "size must be at least 1") @Max(value = 50, message = "size must be at most 50") int size,
			@RequestParam(required = false) String search,
			@RequestParam(required = false) @Min(value = 0, message = "bedrooms cannot be negative") @Max(value = 20, message = "bedrooms must be at most 20") Integer bedrooms,
			@RequestParam(required = false) @Positive(message = "maxRent must be greater than 0") BigDecimal maxRent) {
		return ResponseEntity.ok(ApiResponse.ok(unitService.publicList(page, size, search, bedrooms, maxRent)));
	}

	@GetMapping("/{id}")
	@Operation(summary = "One listed unit with all its photos, advance months and advance amount")
	public ResponseEntity<ApiResponse<PublicUnitResponse>> get(@PathVariable int id) {
		return ResponseEntity.ok(ApiResponse.ok(unitService.publicGet(id)));
	}
}
