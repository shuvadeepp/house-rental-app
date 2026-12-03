package tech.csm.controller;

import java.util.List;

import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.ContentPageResponse;
import tech.csm.service.ContentPageService;

/** The published pages as a tenant sees them, with whether they acknowledged the current version. */
@RestController
@RequestMapping("/api/my/pages")
@Tag(name = "Pages (house rules)", description = "Editable pages such as the house rules, with versions and tenant acknowledgement")
public class MyContentPageController {

	private final ContentPageService pageService;

	public MyContentPageController(ContentPageService pageService) {
		this.pageService = pageService;
	}

	@GetMapping
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "The published pages (no text) with acknowledged=true/false for me")
	public ResponseEntity<ApiResponse<List<ContentPageResponse>>> list(@AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse.ok(pageService.myPages(tenant.userId())));
	}

	@GetMapping("/{slug}")
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "A published page with its text and whether I acknowledged this version")
	public ResponseEntity<ApiResponse<ContentPageResponse>> get(@PathVariable String slug,
			@AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse.ok(pageService.myPage(slug, tenant.userId())));
	}

	@PostMapping("/{slug}/acknowledge")
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "I have read this version. Harmless to repeat. A new version has to be acknowledged again")
	public ResponseEntity<ApiResponse<ContentPageResponse>> acknowledge(@PathVariable String slug,
			@AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse.ok("Thank you", pageService.acknowledge(slug, tenant.userId())));
	}
}
