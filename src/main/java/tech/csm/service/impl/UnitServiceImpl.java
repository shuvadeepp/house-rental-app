package tech.csm.service.impl;

import java.math.BigDecimal;
import java.util.List;

import org.springframework.stereotype.Service;

import tech.csm.dto.AuthUser;
import tech.csm.dto.PageResponse;
import tech.csm.dto.PublicUnitResponse;
import tech.csm.dto.UnitPhotoResponse;
import tech.csm.dto.UnitRequests.CreateUnitRequest;
import tech.csm.dto.UnitRequests.UpdateUnitRequest;
import tech.csm.dto.UnitResponse;
import tech.csm.entity.PublicUnitEntity;
import tech.csm.entity.UnitEntity;
import tech.csm.entity.UnitOption;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.repository.PagedRows;
import tech.csm.repository.UnitPhotoRepository;
import tech.csm.repository.UnitRepository;
import tech.csm.service.UnitService;
import tech.csm.util.AmenitiesJson;

@Service
public class UnitServiceImpl implements UnitService {

	private final UnitRepository unitRepository;
	private final UnitPhotoRepository photoRepository;

	public UnitServiceImpl(UnitRepository unitRepository, UnitPhotoRepository photoRepository) {
		this.unitRepository = unitRepository;
		this.photoRepository = photoRepository;
	}

	@Override
	public PageResponse<UnitResponse> list(int page, int size, String search, Integer floorId, Integer statusId,
			Boolean listed, boolean includeInactive) {
		PagedRows<UnitEntity> rows = unitRepository.findAll(page, size, blankToNull(search), floorId, statusId,
				listed, includeInactive);
		return PageResponse.of(rows.rows().stream().map(UnitResponse::from).toList(), page, size,
				rows.totalRows());
	}

	@Override
	public List<UnitOption> dropdown() {
		return unitRepository.dropdown();
	}

	@Override
	public UnitResponse get(int unitId) {
		return unitRepository.findById(unitId).map(UnitResponse::from)
				.orElseThrow(() -> new ResourceNotFoundException("Unit not found"));
	}

	@Override
	public UnitResponse create(CreateUnitRequest r, AuthUser actor) {
		Integer id = unitRepository.insert(r.code().trim(), r.name().trim(), blankToNull(r.description()),
				r.floorId(), r.bedrooms(), r.bathrooms(), r.areaSqft(), r.monthlyRent(), r.maintenance(),
				r.securityDeposit(), r.advanceMonths(), AmenitiesJson.toJson(r.amenities()), actor.userId()).orThrow().newId();
		return get(id);
	}

	@Override
	public UnitResponse update(int unitId, UpdateUnitRequest r, AuthUser actor) {
		unitRepository.update(unitId, r.name().trim(), blankToNull(r.description()), r.floorId(), r.bedrooms(),
				r.bathrooms(), r.areaSqft(), r.monthlyRent(), r.maintenance(), r.securityDeposit(), r.advanceMonths(), AmenitiesJson.toJson(r.amenities()), actor.userId()).orThrow();
		return get(unitId);
	}

	@Override
	public UnitResponse setStatus(int unitId, int statusId, AuthUser actor) {
		unitRepository.setStatus(unitId, statusId, actor.userId()).orThrow();
		return get(unitId);
	}

	@Override
	public UnitResponse setListed(int unitId, boolean listed, AuthUser actor) {
		unitRepository.setListed(unitId, listed, actor.userId()).orThrow();
		return get(unitId);
	}

	@Override
	public void delete(int unitId, AuthUser actor) {
		unitRepository.delete(unitId, actor.userId()).orThrow();
	}

	@Override
	public UnitResponse restore(int unitId, AuthUser actor) {
		unitRepository.restore(unitId, actor.userId()).orThrow();
		return get(unitId);
	}

	@Override
	public PageResponse<PublicUnitResponse> publicList(int page, int size, String search, Integer bedrooms,
			BigDecimal maxRent) {
		PagedRows<PublicUnitEntity> rows = unitRepository.findPublic(page, size, blankToNull(search), bedrooms,
				maxRent);
		return PageResponse.of(rows.rows().stream().map(u -> PublicUnitResponse.from(u, null)).toList(), page,
				size, rows.totalRows());
	}

	@Override
	public PublicUnitResponse publicGet(int unitId) {
		PublicUnitEntity unit = unitRepository.findPublicById(unitId)
				.orElseThrow(() -> new ResourceNotFoundException("Unit not found"));
		List<UnitPhotoResponse> photos = photoRepository.findByUnit(unitId).stream().map(UnitPhotoResponse::from)
				.toList();
		return PublicUnitResponse.from(unit, photos);
	}

	private static String blankToNull(String value) {
		return value == null || value.isBlank() ? null : value.trim();
	}
}
