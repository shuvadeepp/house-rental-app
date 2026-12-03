package tech.csm.controller;

import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.ContentPageResponse;
import tech.csm.service.ContentPageService;

/** The published pages without a login (for example the house rules shown to applicants). */
@RestController
@RequestMapping("/api/public/pages")
@Tag(name = "Public", description = "Open to everybody, no login")
public class PublicContentPageController {

	private final ContentPageService pageService;

	public PublicContentPageController(ContentPageService pageService) {
		this.pageService = pageService;
	}

	@GetMapping("/{slug}")
	@Operation(summary = "The current published version of a page, e.g. /api/public/pages/rules (404 if it does not exist or is not published)")
	public ResponseEntity<ApiResponse<ContentPageResponse>> get(@PathVariable String slug) {
		return ResponseEntity.ok(ApiResponse.ok(pageService.publicPage(slug)));
	}
}
