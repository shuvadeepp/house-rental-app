package tech.csm.service;

import tech.csm.dto.AuthUser;
import tech.csm.dto.EndTenanciesResponse;
import tech.csm.dto.PageResponse;
import tech.csm.dto.TenancyRequests.ChangeMoveOutRequest;
import tech.csm.dto.TenancyRequests.InspectionRequest;
import tech.csm.dto.TenancyRequests.OwnerNoticeRequest;
import tech.csm.dto.TenancyRequests.RefundRequest;
import tech.csm.dto.TenancyResponse;

public interface TenancyService {

	/** userFilter null = owner/admin (all tenancies); a tenant's own id restricts to their tenancies. */
	PageResponse<TenancyResponse> list(int page, int size, String search, String status, Integer unitId,
			String inspection, Integer userFilter);

	TenancyResponse get(int tenancyId, Integer userFilter);

	/** The tenant's live tenancy, or their latest ended one. */
	TenancyResponse mine(int userId);

	/** The tenant's MOVE-OUT button. */
	TenancyResponse tenantMoveOut(AuthUser tenant);

	TenancyResponse ownerMoveOut(int tenancyId, OwnerNoticeRequest request, AuthUser owner);

	TenancyResponse changeMoveOut(int tenancyId, ChangeMoveOutRequest request, AuthUser owner);

	TenancyResponse recordInspection(int tenancyId, InspectionRequest request, AuthUser owner);

	/** The owner ends a tenancy whose move-out date has come (today or earlier). */
	TenancyResponse endNow(int tenancyId, AuthUser owner);

	/** The nightly job: end every tenancy whose move-out date was yesterday or earlier. */
	EndTenanciesResponse endDueTenancies();

	TenancyResponse refundAdvance(int tenancyId, RefundRequest request, AuthUser owner);
}
