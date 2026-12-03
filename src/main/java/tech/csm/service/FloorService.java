package tech.csm.service;

import java.util.List;

import tech.csm.dto.AuthUser;
import tech.csm.dto.FloorRequests.CreateFloorRequest;
import tech.csm.dto.FloorRequests.UpdateFloorRequest;
import tech.csm.dto.FloorResponse;
import tech.csm.dto.PageResponse;
import tech.csm.entity.FloorOption;

public interface FloorService {

	List<FloorOption> dropdown();

	PageResponse<FloorResponse> list(int page, int size, String search, boolean includeInactive);

	FloorResponse get(int floorId);

	FloorResponse create(CreateFloorRequest request, AuthUser actor);

	FloorResponse update(int floorId, UpdateFloorRequest request, AuthUser actor);

	void delete(int floorId, AuthUser actor);
}
