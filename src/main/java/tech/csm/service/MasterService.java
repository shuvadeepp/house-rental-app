package tech.csm.service;

import java.util.List;

import tech.csm.constants.MasterKey;
import tech.csm.dto.AuthUser;
import tech.csm.dto.DropdownItem;
import tech.csm.dto.MasterRequests.CreateMasterRequest;
import tech.csm.dto.MasterRequests.UpdateMasterRequest;
import tech.csm.dto.MasterResponse;
import tech.csm.dto.PageResponse;

public interface MasterService {

	List<DropdownItem> dropdown(MasterKey master);

	PageResponse<MasterResponse> list(MasterKey master, int page, int size, String search, boolean includeInactive);

	MasterResponse get(MasterKey master, int id);

	MasterResponse create(MasterKey master, CreateMasterRequest request, AuthUser actor);

	MasterResponse update(MasterKey master, int id, UpdateMasterRequest request, AuthUser actor);

	/** Soft delete (only for extensible masters). */
	void delete(MasterKey master, int id, AuthUser actor);
}
