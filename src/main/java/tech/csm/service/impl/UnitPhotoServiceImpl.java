package tech.csm.service.impl;

import java.util.ArrayList;
import java.util.List;

import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;

import tech.csm.dto.AuthUser;
import tech.csm.dto.UnitPhotoResponse;
import tech.csm.dto.UnitRequests.PhotoUpdateRequest;
import tech.csm.entity.UnitPhotoEntity;
import tech.csm.exception.BusinessRuleException;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.exception.ValidationException;
import tech.csm.repository.ProcResult;
import tech.csm.repository.UnitPhotoRepository;
import tech.csm.repository.UnitRepository;
import tech.csm.service.FileStorageService;
import tech.csm.service.UnitPhotoService;

@Service
public class UnitPhotoServiceImpl implements UnitPhotoService {

	private static final int MAX_FILES_PER_REQUEST = 10;
	private static final int MAX_PHOTOS_PER_UNIT = 15;

	private final UnitPhotoRepository photoRepository;
	private final UnitRepository unitRepository;
	private final FileStorageService storage;

	public UnitPhotoServiceImpl(UnitPhotoRepository photoRepository, UnitRepository unitRepository,
			FileStorageService storage) {
		this.photoRepository = photoRepository;
		this.unitRepository = unitRepository;
		this.storage = storage;
	}

	@Override
	public List<UnitPhotoResponse> list(int unitId) {
		requireUnit(unitId);
		return photoRepository.findByUnit(unitId).stream().map(UnitPhotoResponse::from).toList();
	}

	@Override
	public List<UnitPhotoResponse> upload(int unitId, List<MultipartFile> files, AuthUser actor) {
		requireUnit(unitId);
		List<MultipartFile> real = files == null ? List.of() : files.stream().filter(f -> f != null).toList();
		if (real.isEmpty()) {
			throw new ValidationException("Choose at least one image");
		}
		if (real.size() > MAX_FILES_PER_REQUEST) {
			throw new ValidationException("Upload at most " + MAX_FILES_PER_REQUEST + " images at a time");
		}
		int room = MAX_PHOTOS_PER_UNIT - photoRepository.findByUnit(unitId).size();
		if (real.size() > room) {
			throw new BusinessRuleException("This unit can have at most " + MAX_PHOTOS_PER_UNIT
					+ " photos. You can add " + Math.max(room, 0) + " more");
		}

		// check EVERY file first, so one bad file means nothing at all is stored
		real.forEach(storage::validate);

		List<UnitPhotoResponse> added = new ArrayList<>();
		for (MultipartFile file : real) {
			String path = storage.store(file, "units/" + unitId);
			ProcResult result = photoRepository.insert(unitId, path, null, actor.userId());
			if (!result.isSuccess()) {
				storage.deleteQuietly(path);
				result.orThrow();
			}
			photoRepository.findByUnit(unitId).stream().filter(p -> p.id().equals(result.newId())).findFirst()
					.ifPresent(p -> added.add(UnitPhotoResponse.from(p)));
		}
		return added;
	}

	@Override
	public UnitPhotoResponse update(int photoId, PhotoUpdateRequest request, AuthUser actor) {
		photoRepository.update(photoId, request.caption(), request.sortOrder(), actor.userId()).orThrow();
		return UnitPhotoResponse.from(requirePhoto(photoId));
	}

	@Override
	public UnitPhotoResponse setCover(int photoId, AuthUser actor) {
		photoRepository.setCover(photoId, actor.userId()).orThrow();
		return UnitPhotoResponse.from(requirePhoto(photoId));
	}

	@Override
	public void delete(int photoId, AuthUser actor) {
		photoRepository.delete(photoId, actor.userId()).orThrow();
	}

	@Override
	public PhotoFile download(int photoId, AuthUser callerOrNull) {
		UnitPhotoEntity photo = requirePhoto(photoId);
		boolean staff = callerOrNull != null && (callerOrNull.isOwner() || callerOrNull.isAdmin());
		if (!photo.publicVisible() && !staff) {
			// do not reveal that a private photo exists
			throw new ResourceNotFoundException("Photo not found");
		}
		return new PhotoFile(storage.load(photo.filePath()), storage.contentTypeOf(photo.filePath()),
				photo.publicVisible());
	}

	private void requireUnit(int unitId) {
		if (unitRepository.findById(unitId).isEmpty()) {
			throw new ResourceNotFoundException("Unit not found");
		}
	}

	private UnitPhotoEntity requirePhoto(int photoId) {
		return photoRepository.findById(photoId)
				.orElseThrow(() -> new ResourceNotFoundException("Photo not found"));
	}
}
