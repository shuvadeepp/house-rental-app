package tech.csm.service;

import java.util.List;

import org.springframework.core.io.Resource;
import org.springframework.web.multipart.MultipartFile;

import tech.csm.dto.AuthUser;
import tech.csm.dto.DamageRequests.DecisionRequest;
import tech.csm.dto.DamageRequests.OwnerReportRequest;
import tech.csm.dto.DamageRequests.RejectRequest;
import tech.csm.dto.DamageRequests.StatusRequest;
import tech.csm.dto.DamageRequests.TenantReportRequest;
import tech.csm.dto.DamageResponse;
import tech.csm.dto.PageResponse;

public interface DamageService {

	/** The request and a sentence about what happened (e.g. which bill was created). */
	record Outcome(String message, DamageResponse request) {
	}

	record PhotoFile(Resource resource, String contentType) {
	}

	/** userFilter null = owner/admin (all requests); a tenant's own id restricts to their requests. */
	PageResponse<DamageResponse> list(int page, int size, String search, String status, String severity,
			Integer categoryId, Integer tenancyId, Integer unitId, Integer userFilter);

	/** With photos and history. A tenant (userFilter) gets a 404 for a request that is not theirs. */
	DamageResponse get(int requestId, Integer userFilter);

	DamageResponse report(TenantReportRequest request, AuthUser tenant);

	DamageResponse raise(OwnerReportRequest request, AuthUser owner);

	/** Adds photos. A tenant's photos are always stage REPORT; the owner picks REPORT, INSPECTION or RESOLUTION. */
	DamageResponse addPhotos(int requestId, List<MultipartFile> files, String stage, AuthUser actor);

	Outcome decide(int requestId, DecisionRequest request, AuthUser owner);

	DamageResponse reject(int requestId, RejectRequest request, AuthUser owner);

	DamageResponse changeStatus(int requestId, StatusRequest request, AuthUser owner);

	/** Creates the damage bill of an approved request again (after a failure). Safe to repeat. */
	Outcome createBill(int requestId, AuthUser owner);

	PhotoFile photo(int photoId, AuthUser caller);
}
