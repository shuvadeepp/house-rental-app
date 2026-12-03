package tech.csm.controller;

import org.springframework.core.io.Resource;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import tech.csm.dto.AuthUser;
import tech.csm.service.DamageService;
import tech.csm.service.DamageService.PhotoFile;

/**
 * Streams a damage photo by id. The client never supplies a file path, only the photo id. Damage photos are
 * private: owner/admin see all, a tenant sees only photos of their own requests (404 otherwise).
 */
@RestController
@RequestMapping("/api/damage-photos")
@Tag(name = "Damage requests", description = "Reported issues and damage: owner decision, repair progress and the separate damage bill (owner/admin)")
public class DamagePhotoFileController {

	private final DamageService damageService;

	public DamagePhotoFileController(DamageService damageService) {
		this.damageService = damageService;
	}

	@GetMapping("/{photoId}/file")
	@PreAuthorize("isAuthenticated()")
	@Operation(summary = "The image itself (needs a token: owner/admin any, a tenant only their own requests)")
	public ResponseEntity<Resource> file(@PathVariable int photoId, @AuthenticationPrincipal AuthUser caller) {
		PhotoFile file = damageService.photo(photoId, caller);
		return ResponseEntity.ok().contentType(MediaType.parseMediaType(file.contentType()))
				.cacheControl(CacheControl.noStore()).header("X-Content-Type-Options", "nosniff")
				.body(file.resource());
	}
}
