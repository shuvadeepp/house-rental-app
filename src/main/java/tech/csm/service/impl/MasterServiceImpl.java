package tech.csm.service.impl;

import java.util.List;

import org.springframework.stereotype.Service;

import tech.csm.constants.MasterKey;
import tech.csm.dto.AuthUser;
import tech.csm.dto.DropdownItem;
import tech.csm.dto.MasterRequests.CreateMasterRequest;
import tech.csm.dto.MasterRequests.UpdateMasterRequest;
import tech.csm.dto.MasterResponse;
import tech.csm.dto.PageResponse;
import tech.csm.entity.MasterItem;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.repository.MasterRepository;
import tech.csm.repository.PagedRows;
import tech.csm.service.MasterService;

@Service
public class MasterServiceImpl implements MasterService {

	private final MasterRepository masterRepository;

	public MasterServiceImpl(MasterRepository masterRepository) {
		this.masterRepository = masterRepository;
	}

	@Override
	public List<DropdownItem> dropdown(MasterKey master) {
		return masterRepository.dropdown(master);
	}

	@Override
	public PageResponse<MasterResponse> list(MasterKey master, int page, int size, String search,
			boolean includeInactive) {
		PagedRows<MasterItem> rows = masterRepository.findAll(master, page, size, blankToNull(search),
				includeInactive);
		return PageResponse.of(rows.rows().stream().map(MasterResponse::from).toList(), page, size,
				rows.totalRows());
	}

	@Override
	public MasterResponse get(MasterKey master, int id) {
		return masterRepository.findById(master, id).map(MasterResponse::from)
				.orElseThrow(() -> new ResourceNotFoundException("Record not found"));
	}

	@Override
	public MasterResponse create(MasterKey master, CreateMasterRequest request, AuthUser actor) {
		Integer newId = masterRepository.insert(master, request.code().trim(), request.name().trim(),
				request.sortOrder(), actor.userId()).orThrow().newId();
		return get(master, newId);
	}

	@Override
	public MasterResponse update(MasterKey master, int id, UpdateMasterRequest request, AuthUser actor) {
		masterRepository.update(master, id, request.name().trim(), request.sortOrder(), request.active(),
				actor.userId()).orThrow();
		return get(master, id);
	}

	@Override
	public void delete(MasterKey master, int id, AuthUser actor) {
		masterRepository.delete(master, id, actor.userId()).orThrow();
	}

	private static String blankToNull(String value) {
		return value == null || value.isBlank() ? null : value.trim();
	}
}
