package tech.csm.service.impl;

import java.util.List;
import java.util.Map;
import java.util.Set;

import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;

import tech.csm.dto.AuthUser;
import tech.csm.dto.DamageRequests.DecisionRequest;
import tech.csm.dto.DamageRequests.OwnerReportRequest;
import tech.csm.dto.DamageRequests.RejectRequest;
import tech.csm.dto.DamageRequests.StatusRequest;
import tech.csm.dto.DamageRequests.TenantReportRequest;
import tech.csm.dto.DamageResponse;
import tech.csm.dto.PageResponse;
import tech.csm.entity.DamageEntity;
import tech.csm.entity.DamagePhotoEntity;
import tech.csm.entity.TenancyEntity;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.exception.ValidationException;
import tech.csm.repository.DamageRepository;
import tech.csm.repository.PagedRows;
import tech.csm.repository.ProcResult;
import tech.csm.repository.TenancyRepository;
import tech.csm.service.DamageService;
import tech.csm.service.FileStorageService;

@Service
public class DamageServiceImpl implements DamageService {

	private static final int MAX_FILES_PER_REQUEST = 10;
	private static final Set<String> STATUSES = Set.of("SUBMITTED", "UNDER_REVIEW", "APPROVED", "REJECTED",
			"IN_PROGRESS", "RESOLVED", "CLOSED");
	private static final Set<String> SEVERITIES = Set.of("MAJOR", "MINOR");
	private static final Set<String> STAGES = Set.of("REPORT", "INSPECTION", "RESOLUTION");
	/** What the owner may move a request to by hand (approve and reject have their own calls). */
	private static final Map<String, Integer> MOVES = Map.of("UNDER_REVIEW", 2, "IN_PROGRESS", 5, "RESOLVED", 6,
			"CLOSED", 7);

	private final DamageRepository damageRepository;
	private final TenancyRepository tenancyRepository;
	private final FileStorageService storage;

	public DamageServiceImpl(DamageRepository damageRepository, TenancyRepository tenancyRepository,
			FileStorageService storage) {
		this.damageRepository = damageRepository;
		this.tenancyRepository = tenancyRepository;
		this.storage = storage;
	}

	// ============================================================== reads

	@Override
	public PageResponse<DamageResponse> list(int page, int size, String search, String status, String severity,
			Integer categoryId, Integer tenancyId, Integer unitId, Integer userFilter) {
		if (status != null && !status.isBlank() && !STATUSES.contains(status.trim().toUpperCase())) {
			throw new ValidationException("status must be one of " + String.join(", ", STATUSES));
		}
		if (severity != null && !severity.isBlank() && !SEVERITIES.contains(severity.trim().toUpperCase())) {
			throw new ValidationException("severity must be MAJOR or MINOR");
		}
		PagedRows<DamageEntity> rows = damageRepository.findAll(page, size, blankToNull(search), blankToNull(status),
				blankToNull(severity), categoryId, tenancyId, unitId, userFilter);
		return PageResponse.of(rows.rows().stream().map(d -> DamageResponse.from(d, null, null)).toList(), page, size,
				rows.totalRows());
	}

	@Override
	public DamageResponse get(int requestId, Integer userFilter) {
		DamageEntity damage = damageRepository.findById(requestId, userFilter)
				.orElseThrow(() -> new ResourceNotFoundException("Damage request not found"));
		return DamageResponse.from(damage, damageRepository.findPhotos(requestId), damageRepository.findLog(requestId));
	}

	// ============================================================ reporting

	@Override
	public DamageResponse report(TenantReportRequest request, AuthUser tenant) {
		TenancyEntity tenancy = tenancyRepository.findAll(1, 1, null, null, null, tenant.userId(), null).rows()
				.stream().findFirst().orElseThrow(() -> new ResourceNotFoundException("You do not have a tenancy yet"));
		Integer id = damageRepository.create(tenancy.id(), tenant.userId(), request.categoryId(),
				request.title().trim(), blankToNull(request.description()), tenant.userId()).orThrow().newId();
		return get(id, tenant.userId());
	}

	@Override
	public DamageResponse raise(OwnerReportRequest request, AuthUser owner) {
		Integer id = damageRepository.create(request.tenancyId(), null, request.categoryId(), request.title().trim(),
				blankToNull(request.description()), owner.userId()).orThrow().newId();
		return get(id, null);
	}

	@Override
	public DamageResponse addPhotos(int requestId, List<MultipartFile> files, String stage, AuthUser actor) {
		Integer userFilter = actor.isTenant() ? actor.userId() : null;
		// a tenant gets a 404 for a request that is not theirs, before anything is stored
		damageRepository.findById(requestId, userFilter)
				.orElseThrow(() -> new ResourceNotFoundException("Damage request not found"));

		String useStage = actor.isTenant() ? "REPORT" : (blankToNull(stage) == null ? "INSPECTION" : stage.trim().toUpperCase());
		if (!STAGES.contains(useStage)) {
			throw new ValidationException("stage must be REPORT, INSPECTION or RESOLUTION");
		}
		List<MultipartFile> real = files == null ? List.of() : files.stream().filter(f -> f != null).toList();
		if (real.isEmpty()) {
			throw new ValidationException("Choose at least one image");
		}
		if (real.size() > MAX_FILES_PER_REQUEST) {
			throw new ValidationException("Upload at most " + MAX_FILES_PER_REQUEST + " images at a time");
		}
		// check EVERY file first, so one bad file means nothing at all is stored
		real.forEach(storage::validate);

		for (MultipartFile file : real) {
			String path = storage.store(file, "damage/" + requestId);
			ProcResult result = damageRepository.insertPhoto(requestId, userFilter, path, useStage, actor.userId());
			if (!result.isSuccess()) {
				storage.deleteQuietly(path);
				result.orThrow();
			}
		}
		return get(requestId, userFilter);
	}

	// ============================================================== decisions

	@Override
	public Outcome decide(int requestId, DecisionRequest request, AuthUser owner) {
		String severity = request.severity().trim().toUpperCase();
		if (!SEVERITIES.contains(severity)) {
			throw new ValidationException("severity must be MAJOR or MINOR");
		}
		ProcResult result = damageRepository.decide(requestId, "MAJOR".equals(severity) ? 1 : 2,
				request.estimatedAmount(), request.tenantSharePercent(), blankToNull(request.note()), owner.userId())
				.orThrow();
		return new Outcome(result.message(), get(requestId, null));
	}

	@Override
	public DamageResponse reject(int requestId, RejectRequest request, AuthUser owner) {
		damageRepository.reject(requestId, request.reason().trim(), owner.userId()).orThrow();
		return get(requestId, null);
	}

	@Override
	public DamageResponse changeStatus(int requestId, StatusRequest request, AuthUser owner) {
		Integer to = MOVES.get(request.status().trim().toUpperCase());
		if (to == null) {
			throw new ValidationException(
					"status must be UNDER_REVIEW, IN_PROGRESS, RESOLVED or CLOSED. Use the decision or reject call to approve or reject");
		}
		damageRepository.changeStatus(requestId, to, blankToNull(request.comment()), owner.userId()).orThrow();
		return get(requestId, null);
	}

	@Override
	public Outcome createBill(int requestId, AuthUser owner) {
		ProcResult result = damageRepository.createBill(requestId, owner.userId()).orThrow();
		return new Outcome(result.message(), get(requestId, null));
	}

	// ================================================================ photos

	@Override
	public PhotoFile photo(int photoId, AuthUser caller) {
		Integer userFilter = caller.isTenant() ? caller.userId() : null;
		DamagePhotoEntity photo = damageRepository.findPhoto(photoId, userFilter)
				.orElseThrow(() -> new ResourceNotFoundException("Photo not found"));
		return new PhotoFile(storage.load(photo.filePath()), storage.contentTypeOf(photo.filePath()));
	}

	private static String blankToNull(String value) {
		return value == null || value.isBlank() ? null : value.trim();
	}
}
