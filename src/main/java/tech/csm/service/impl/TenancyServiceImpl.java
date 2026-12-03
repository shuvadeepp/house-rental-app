package tech.csm.service.impl;

import java.time.LocalDate;
import java.time.ZoneId;
import java.util.Set;

import org.springframework.stereotype.Service;

import tech.csm.dto.AuthUser;
import tech.csm.dto.EndTenanciesResponse;
import tech.csm.dto.PageResponse;
import tech.csm.dto.TenancyRequests.ChangeMoveOutRequest;
import tech.csm.dto.TenancyRequests.InspectionRequest;
import tech.csm.dto.TenancyRequests.OwnerNoticeRequest;
import tech.csm.dto.TenancyRequests.RefundRequest;
import tech.csm.dto.TenancyResponse;
import tech.csm.entity.TenancyEntity;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.exception.ValidationException;
import tech.csm.repository.PagedRows;
import tech.csm.repository.ProcResult;
import tech.csm.repository.TenancyRepository;
import tech.csm.service.TenancyService;

@Service
public class TenancyServiceImpl implements TenancyService {

	/** Dates follow the owner's local calendar, not the server's. */
	private static final ZoneId ZONE = ZoneId.of("Asia/Kolkata");
	private static final Set<String> STATUSES = Set.of("ACTIVE", "NOTICE_GIVEN", "ENDED");
	private static final Set<String> INSPECTION = Set.of("PENDING", "DONE");

	private final TenancyRepository tenancyRepository;

	public TenancyServiceImpl(TenancyRepository tenancyRepository) {
		this.tenancyRepository = tenancyRepository;
	}

	// ============================================================== reads

	@Override
	public PageResponse<TenancyResponse> list(int page, int size, String search, String status, Integer unitId,
			String inspection, Integer userFilter) {
		if (status != null && !status.isBlank() && !STATUSES.contains(status.trim().toUpperCase())) {
			throw new ValidationException("status must be one of " + String.join(", ", STATUSES));
		}
		if (inspection != null && !inspection.isBlank() && !INSPECTION.contains(inspection.trim().toUpperCase())) {
			throw new ValidationException("inspection must be PENDING or DONE");
		}
		PagedRows<TenancyEntity> rows = tenancyRepository.findAll(page, size, blankToNull(search),
				blankToNull(status), unitId, userFilter, blankToNull(inspection));
		boolean forTenant = userFilter != null;
		return PageResponse.of(rows.rows().stream().map(t -> TenancyResponse.from(t, forTenant)).toList(), page, size,
				rows.totalRows());
	}

	@Override
	public TenancyResponse get(int tenancyId, Integer userFilter) {
		TenancyEntity tenancy = tenancyRepository.findById(tenancyId, userFilter)
				.orElseThrow(() -> new ResourceNotFoundException("Tenancy not found"));
		return TenancyResponse.from(tenancy, userFilter != null);
	}

	@Override
	public TenancyResponse mine(int userId) {
		return TenancyResponse.from(latest(userId), true);
	}

	// ============================================================== notice

	@Override
	public TenancyResponse tenantMoveOut(AuthUser tenant) {
		TenancyEntity current = latest(tenant.userId());
		if ("ENDED".equals(current.statusCode())) {
			throw new ResourceNotFoundException("You do not have a live tenancy");
		}
		tenancyRepository.giveNotice(current.id(), tenant.userId(), null, null, tenant.userId()).orThrow();
		return get(current.id(), tenant.userId());
	}

	@Override
	public TenancyResponse ownerMoveOut(int tenancyId, OwnerNoticeRequest request, AuthUser owner) {
		tenancyRepository.giveNotice(tenancyId, null, request == null ? null : request.moveOutDate(),
				request == null ? null : blankToNull(request.note()), owner.userId()).orThrow();
		return get(tenancyId, null);
	}

	@Override
	public TenancyResponse changeMoveOut(int tenancyId, ChangeMoveOutRequest request, AuthUser owner) {
		tenancyRepository.changeMoveOut(tenancyId, request.moveOutDate(), request.reason().trim(), owner.userId())
				.orThrow();
		return get(tenancyId, null);
	}

	// ======================================================= inspection / end

	@Override
	public TenancyResponse recordInspection(int tenancyId, InspectionRequest request, AuthUser owner) {
		tenancyRepository.recordInspection(tenancyId, request.inspectedOn(), request.damageFound(),
				blankToNull(request.notes()), owner.userId()).orThrow();
		return get(tenancyId, null);
	}

	@Override
	public TenancyResponse endNow(int tenancyId, AuthUser owner) {
		tenancyRepository.endDue(LocalDate.now(ZONE), tenancyId, owner.userId()).orThrow();
		return get(tenancyId, null);
	}

	@Override
	public EndTenanciesResponse endDueTenancies() {
		LocalDate cutoff = LocalDate.now(ZONE).minusDays(1);
		ProcResult result = tenancyRepository.endDue(cutoff, null, null).orThrow();
		return new EndTenanciesResponse(cutoff, result.intOut("p_ended"));
	}

	// ================================================================ refund

	@Override
	public TenancyResponse refundAdvance(int tenancyId, RefundRequest request, AuthUser owner) {
		tenancyRepository.recordRefund(tenancyId, request.amount(), request.methodId(),
				blankToNull(request.referenceNo()), owner.userId()).orThrow();
		return get(tenancyId, null);
	}

	// ============================================================== helpers

	/** A tenant's live tenancy first, else their latest ended one (the list is ordered that way). */
	private TenancyEntity latest(int userId) {
		return tenancyRepository.findAll(1, 1, null, null, null, userId, null).rows().stream().findFirst()
				.orElseThrow(() -> new ResourceNotFoundException("You do not have a tenancy yet"));
	}

	private static String blankToNull(String value) {
		return value == null || value.isBlank() ? null : value.trim();
	}
}
