package tech.csm.service;

import java.math.BigDecimal;
import java.util.List;

import tech.csm.dto.AuthUser;
import tech.csm.dto.PageResponse;
import tech.csm.dto.PublicUnitResponse;
import tech.csm.dto.UnitRequests.CreateUnitRequest;
import tech.csm.dto.UnitRequests.UpdateUnitRequest;
import tech.csm.dto.UnitResponse;
import tech.csm.entity.UnitOption;

public interface UnitService {

	// ---- owner / admin
	PageResponse<UnitResponse> list(int page, int size, String search, Integer floorId, Integer statusId,
			Boolean listed, boolean includeInactive);

	List<UnitOption> dropdown();

	UnitResponse get(int unitId);

	UnitResponse create(CreateUnitRequest request, AuthUser actor);

	UnitResponse update(int unitId, UpdateUnitRequest request, AuthUser actor);

	/** The owner's "enable / disable for rent" switch (AVAILABLE, OCCUPIED, NOT_FOR_RENT). */
	UnitResponse setStatus(int unitId, int statusId, AuthUser actor);

	/** The owner's "show on the public site" switch. */
	UnitResponse setListed(int unitId, boolean listed, AuthUser actor);

	void delete(int unitId, AuthUser actor);

	UnitResponse restore(int unitId, AuthUser actor);

	// ---- public (no login)
	PageResponse<PublicUnitResponse> publicList(int page, int size, String search, Integer bedrooms,
			BigDecimal maxRent);

	/** One listed unit with all its photos. 404 when the unit is not on the public listing. */
	PublicUnitResponse publicGet(int unitId);
}
