package tech.csm.dto;

import java.time.LocalDateTime;

import com.fasterxml.jackson.annotation.JsonInclude;

import tech.csm.entity.AgreementVersionEntity;

/**
 * One version of a tenancy's agreement. {@code body} is only in the detail, not in the list.
 * {@code current} is true for the version the tenant has to accept; {@code accepted} says whether they did.
 * {@code acceptedIp} is only shown to the owner/admin. {@code pdfUrl} streams the PDF (needs a token).
 */
public record AgreementResponse(Integer id, Integer tenancyId, Integer versionNo, boolean current, boolean accepted,
		LocalDateTime acceptedAt, @JsonInclude(JsonInclude.Include.NON_NULL) String acceptedIp, String note,
		String changedBy, LocalDateTime createdAt, Integer bodyLength, String pdfUrl,
		@JsonInclude(JsonInclude.Include.NON_NULL) Unit unit,
		@JsonInclude(JsonInclude.Include.NON_NULL) AgreementTenant tenant,
		@JsonInclude(JsonInclude.Include.NON_NULL) String body) {

	public record Unit(Integer id, String code, String name) {
	}

	public record AgreementTenant(Integer id, String name) {
	}

	public static AgreementResponse from(AgreementVersionEntity v, boolean forTenant) {
		String pdfUrl = (forTenant ? "/api/my/agreement/" : "/api/agreements/") + v.id() + "/pdf";
		Unit unit = v.unitId() == null ? null : new Unit(v.unitId(), v.unitCode(), v.unitName());
		AgreementTenant tenant = v.userId() == null ? null : new AgreementTenant(v.userId(), v.tenantName());
		return new AgreementResponse(v.id(), v.tenancyId(), v.versionNo(), v.current(), v.acceptedAt() != null,
				v.acceptedAt(), forTenant ? null : v.acceptedIp(), v.note(), v.changedByName(), v.createdAt(),
				v.bodyLength(), pdfUrl, unit, tenant, v.body());
	}
}
