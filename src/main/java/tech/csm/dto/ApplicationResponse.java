package tech.csm.dto;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import com.fasterxml.jackson.annotation.JsonInclude;

import tech.csm.entity.ApplicationEntity;

/**
 * An application as the owner/admin screens see it. {@code advanceStatus} is NOT_PAID, PAID,
 * REFUND_DUE (paid but rejected/withdrawn) or REFUNDED. The three lists are only filled on the
 * detail endpoint, not in lists.
 */
public record ApplicationResponse(Integer id, String applicationNo, Integer unitId, String unitCode,
		String unitName, String applicantName, String phone, String email, String occupation, String employer,
		Integer familyMembers, boolean hasPets, LocalDate preferredMoveIn, Integer expectedStayMonths,
		String message, Integer advanceMonths, BigDecimal advanceAmount, BigDecimal monthlyRent,
		BigDecimal maintenance, Integer statusId, String status, String statusName, LocalDateTime visitAt,
		String ownerNote, String rejectionReason, Integer userId, Integer tenancyId, String reviewedByName,
		LocalDateTime reviewedAt, String advanceStatus, Integer occupantCount, String photoUrl,
		LocalDateTime createdAt, LocalDateTime updatedAt,
		@JsonInclude(JsonInclude.Include.NON_NULL) List<OccupantResponse> occupants,
		@JsonInclude(JsonInclude.Include.NON_NULL) List<ApplicationDocumentResponse> documents,
		@JsonInclude(JsonInclude.Include.NON_NULL) List<PaymentResponse> payments) {

	public static ApplicationResponse from(ApplicationEntity a, List<OccupantResponse> occupants,
			List<ApplicationDocumentResponse> documents, List<PaymentResponse> payments) {
		return new ApplicationResponse(a.id(), a.applicationNo(), a.unitId(), a.unitCode(), a.unitName(),
				a.applicantName(), a.phone(), a.email(), a.occupation(), a.employer(), a.familyMembers(),
				a.hasPets(), a.preferredMoveIn(), a.expectedStayMonths(), a.message(), a.advanceMonths(),
				a.advanceAmount(), a.monthlyRent(), a.maintenanceCharge(), a.statusId(), a.statusCode(),
				a.statusName(), a.visitAt(), a.ownerNote(), a.rejectionReason(), a.userId(), a.tenancyId(),
				a.reviewedByName(), a.reviewedAt(), a.advanceStatus(), a.occupantCount(),
				ApplicationDocumentResponse.urlFor(a.photoDocumentId()), a.createdAt(), a.updatedAt(), occupants,
				documents, payments);
	}
}
