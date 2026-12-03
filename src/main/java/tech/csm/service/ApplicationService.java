package tech.csm.service;

import java.time.LocalDate;

import org.springframework.core.io.Resource;
import org.springframework.web.multipart.MultipartFile;

import tech.csm.dto.ApplicationRequests.AdvancePaymentRequest;
import tech.csm.dto.ApplicationRequests.ApproveRequest;
import tech.csm.dto.ApplicationRequests.RefundRequest;
import tech.csm.dto.ApplicationRequests.RejectRequest;
import tech.csm.dto.ApplicationRequests.ScheduleVisitRequest;
import tech.csm.dto.ApplicationRequests.SubmitApplicationRequest;
import tech.csm.dto.ApplicationRequests.WithdrawRequest;
import tech.csm.dto.ApplicationResponse;
import tech.csm.dto.ApplicationSubmittedResponse;
import tech.csm.dto.ApplicationSummaryResponse;
import tech.csm.dto.ApprovalResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.PageResponse;
import tech.csm.dto.PublicApplicationStatusResponse;

public interface ApplicationService {

	/** A stored file ready to stream. */
	record StoredFile(Resource resource, String contentType) {
	}

	// ---- public (no login)

	/** Saves the photo, locks the unit's terms on a new application and queues the notifications. */
	ApplicationSubmittedResponse submit(SubmitApplicationRequest request, MultipartFile photo);

	/** The applicant proves who they are with the application number and phone. */
	PublicApplicationStatusResponse publicStatus(String applicationNo, String phone);

	/** Test gateway only (PAYMENT_GATEWAY = MOCK): pays the locked advance. */
	PublicApplicationStatusResponse mockPay(String applicationNo, String phone);

	// ---- owner / admin

	PageResponse<ApplicationResponse> list(int page, int size, String search, Integer statusId, Integer unitId,
			String advanceStatus, LocalDate from, LocalDate to);

	ApplicationSummaryResponse summary();

	/** One application with its occupants, documents and payments. */
	ApplicationResponse get(int applicationId);

	ApplicationResponse scheduleVisit(int applicationId, ScheduleVisitRequest request, AuthUser actor);

	ApprovalResponse approve(int applicationId, ApproveRequest request, AuthUser actor);

	ApplicationResponse reject(int applicationId, RejectRequest request, AuthUser actor);

	ApplicationResponse withdraw(int applicationId, WithdrawRequest request, AuthUser actor);

	/** The owner records an advance received in cash, by UPI or bank transfer. */
	ApplicationResponse recordAdvance(int applicationId, AdvancePaymentRequest request, AuthUser actor);

	/** The owner refunded the advance of a rejected/withdrawn application by hand. */
	ApplicationResponse recordRefund(int applicationId, RefundRequest request, AuthUser actor);

	/** An applicant document (for example the photo). Owner/admin only. */
	StoredFile document(int documentId);
}
