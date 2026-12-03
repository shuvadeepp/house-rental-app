package tech.csm.service.impl;

import java.util.List;

import org.springframework.stereotype.Service;

import tech.csm.dto.AuthUser;
import tech.csm.dto.FloorRequests.CreateFloorRequest;
import tech.csm.dto.FloorRequests.UpdateFloorRequest;
import tech.csm.dto.FloorResponse;
import tech.csm.dto.PageResponse;
import tech.csm.entity.Floor;
import tech.csm.entity.FloorOption;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.repository.FloorRepository;
import tech.csm.repository.PagedRows;
import tech.csm.service.FloorService;

@Service
public class FloorServiceImpl implements FloorService {

	private final FloorRepository floorRepository;

	public FloorServiceImpl(FloorRepository floorRepository) {
		this.floorRepository = floorRepository;
	}

	@Override
	public List<FloorOption> dropdown() {
		return floorRepository.dropdown();
	}

	@Override
	public PageResponse<FloorResponse> list(int page, int size, String search, boolean includeInactive) {
		PagedRows<Floor> rows = floorRepository.findAll(page, size, blankToNull(search), includeInactive);
		return PageResponse.of(rows.rows().stream().map(FloorResponse::from).toList(), page, size,
				rows.totalRows());
	}

	@Override
	public FloorResponse get(int floorId) {
		return floorRepository.findById(floorId).map(FloorResponse::from)
				.orElseThrow(() -> new ResourceNotFoundException("Floor not found"));
	}

	@Override
	public FloorResponse create(CreateFloorRequest request, AuthUser actor) {
		Integer newId = floorRepository.insert(request.name().trim(), request.sortOrder(), request.ownerOccupied(),
				actor.userId()).orThrow().newId();
		return get(newId);
	}

	@Override
	public FloorResponse update(int floorId, UpdateFloorRequest request, AuthUser actor) {
		floorRepository.update(floorId, request.name().trim(), request.sortOrder(), request.ownerOccupied(),
				request.active(), actor.userId()).orThrow();
		return get(floorId);
	}

	@Override
	public void delete(int floorId, AuthUser actor) {
		floorRepository.delete(floorId, actor.userId()).orThrow();
	}

	private static String blankToNull(String value) {
		return value == null || value.isBlank() ? null : value.trim();
	}
}
