package tech.csm.controller;

import java.util.concurrent.TimeUnit;

import org.springframework.core.io.Resource;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import tech.csm.dto.AuthUser;
import tech.csm.service.UnitPhotoService;
import tech.csm.service.UnitPhotoService.PhotoFile;

/**
 * Streams a unit photo by id. The client never supplies a file path, only the photo id, so
 * path-traversal is impossible. Photos of publicly listed units are open; all others need an
 * owner/admin token (and answer 404 otherwise).
 */
@RestController
@RequestMapping("/api/unit-photos")
@Tag(name = "Units", description = "Rental units, their status, public listing and photos (owner/admin)")
public class UnitPhotoFileController {

	private final UnitPhotoService photoService;

	public UnitPhotoFileController(UnitPhotoService photoService) {
		this.photoService = photoService;
	}

	@GetMapping("/{photoId}/file")
	@Operation(summary = "The image itself (public for listed units, owner/admin otherwise)")
	public ResponseEntity<Resource> file(@PathVariable int photoId, @AuthenticationPrincipal AuthUser caller) {
		PhotoFile file = photoService.download(photoId, caller);
		CacheControl cache = file.publicVisible() ? CacheControl.maxAge(1, TimeUnit.HOURS).cachePublic()
				: CacheControl.noStore();
		return ResponseEntity.ok().contentType(MediaType.parseMediaType(file.contentType())).cacheControl(cache)
				.header("X-Content-Type-Options", "nosniff").body(file.resource());
	}
}
