package tech.csm.controller;

import java.util.List;

import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.ContentPageRequests.SavePageRequest;
import tech.csm.dto.ContentPageResponse;
import tech.csm.dto.PageAcknowledgementsResponse;
import tech.csm.service.ContentPageService;

@RestController
@RequestMapping("/api/pages")
@Tag(name = "Pages (house rules)", description = "Editable pages such as the house rules, with versions and tenant acknowledgement")
public class ContentPageController {

	private final ContentPageService pageService;

	public ContentPageController(ContentPageService pageService) {
		this.pageService = pageService;
	}

	@GetMapping
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Every page (current version, also unpublished) with how many tenants acknowledged it. No text")
	public ResponseEntity<ApiResponse<List<ContentPageResponse>>> list() {
		return ResponseEntity.ok(ApiResponse.ok(pageService.list()));
	}

	@GetMapping("/{slug}")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "A page with its text. The current version, or an older one with ?version=")
	public ResponseEntity<ApiResponse<ContentPageResponse>> get(@PathVariable String slug,
			@RequestParam(required = false) Integer version) {
		return ResponseEntity.ok(ApiResponse.ok(pageService.get(slug, version)));
	}

	@GetMapping("/{slug}/versions")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "The history of a page, newest first, with how many tenants acknowledged each version")
	public ResponseEntity<ApiResponse<List<ContentPageResponse>>> versions(@PathVariable String slug) {
		return ResponseEntity.ok(ApiResponse.ok(pageService.versions(slug)));
	}

	@GetMapping("/{slug}/acknowledgements")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Which resident tenants have and have not acknowledged the CURRENT version (pending first)")
	public ResponseEntity<ApiResponse<PageAcknowledgementsResponse>> acknowledgements(@PathVariable String slug) {
		return ResponseEntity.ok(ApiResponse.ok(pageService.acknowledgements(slug)));
	}

	@PutMapping("/{slug}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Create a page or save a new version of it (nothing changed = nothing saved). slug: a-z, 0-9, dashes. Every tenant must acknowledge a new version again. notifyTenants=true (rules page only) tells the resident tenants")
	public ResponseEntity<ApiResponse<ContentPageResponse>> save(@PathVariable String slug,
			@Valid @RequestBody SavePageRequest request, @AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.ok(ApiResponse.ok("Page saved", pageService.save(slug, request, owner)));
	}
}
