package tech.csm.service;

import java.util.List;

import org.springframework.core.io.Resource;
import org.springframework.web.multipart.MultipartFile;

import tech.csm.dto.AuthUser;
import tech.csm.dto.UnitPhotoResponse;
import tech.csm.dto.UnitRequests.PhotoUpdateRequest;

public interface UnitPhotoService {

	/** A stored image ready to stream, with its MIME type and whether the public may see it. */
	record PhotoFile(Resource resource, String contentType, boolean publicVisible) {
	}

	List<UnitPhotoResponse> list(int unitId);

	/** Adds up to 10 images at once. Every file is checked before anything is stored. */
	List<UnitPhotoResponse> upload(int unitId, List<MultipartFile> files, AuthUser actor);

	UnitPhotoResponse update(int photoId, PhotoUpdateRequest request, AuthUser actor);

	UnitPhotoResponse setCover(int photoId, AuthUser actor);

	/** Soft delete: the photo is hidden, the file stays on disk. */
	void delete(int photoId, AuthUser actor);

	/**
	 * The image bytes. A photo of a publicly listed unit is open to everyone; any other photo is
	 * only for owner/admin and looks like "not found" to everybody else.
	 */
	PhotoFile download(int photoId, AuthUser callerOrNull);
}
