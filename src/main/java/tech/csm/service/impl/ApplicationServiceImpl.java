package tech.csm.service.impl;

import java.time.LocalDate;
import java.util.List;
import java.util.Set;
import java.util.UUID;

import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;

import tech.csm.dto.ApplicationDocumentResponse;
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
import tech.csm.dto.OccupantResponse;
import tech.csm.dto.PageResponse;
import tech.csm.dto.PaymentResponse;
import tech.csm.dto.PublicApplicationStatusResponse;
import tech.csm.entity.ApplicationDocumentEntity;
import tech.csm.entity.ApplicationEntity;
import tech.csm.entity.PublicApplicationStatusEntity;
import tech.csm.entity.Setting;
import tech.csm.exception.BusinessRuleException;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.exception.ValidationException;
import tech.csm.repository.ApplicationRepository;
import tech.csm.repository.PagedRows;
import tech.csm.repository.PaymentRepository;
import tech.csm.repository.ProcResult;
import tech.csm.repository.SettingRepository;
import tech.csm.service.ApplicationService;
import tech.csm.service.FileStorageService;
import tech.csm.util.JsonText;
import tech.csm.util.PhoneUtil;

@Service
public class ApplicationServiceImpl implements ApplicationService {

	/** Payment methods the owner may record by hand: UPI, Cash, Bank transfer, Other. */
	private static final Set<Integer> MANUAL_METHODS = Set.of(1, 4, 5, 7);
	private static final int METHOD_OTHER = 7;

	private final ApplicationRepository applicationRepository;
	private final PaymentRepository paymentRepository;
	private final SettingRepository settingRepository;
	private final FileStorageService storage;

	public ApplicationServiceImpl(ApplicationRepository applicationRepository, PaymentRepository paymentRepository,
			SettingRepository settingRepository, FileStorageService storage) {
		this.applicationRepository = applicationRepository;
		this.paymentRepository = paymentRepository;
		this.settingRepository = settingRepository;
		this.storage = storage;
	}

	// ============================================================== public

	@Override
	public ApplicationSubmittedResponse submit(SubmitApplicationRequest r, MultipartFile photo) {
		// the photo is checked and saved first; if the application is refused the file is removed again
		storage.validate(photo);
		String photoPath = storage.store(photo, "applications/photos");
		ProcResult result;
		try {
			result = applicationRepository.submit(r.unitId(), r.applicantName().trim(),
					PhoneUtil.normalize(r.phone()), blankToNull(r.email()), blankToNull(r.occupation()),
					blankToNull(r.employer()), r.familyMembers(), Boolean.TRUE.equals(r.hasPets()),
					r.preferredMoveIn(), r.expectedStayMonths(), blankToNull(r.message()),
					r.occupants() == null || r.occupants().isEmpty() ? null : JsonText.of(r.occupants()),
					photoPath, safeFileName(photo.getOriginalFilename()));
		} catch (RuntimeException ex) {
			storage.deleteQuietly(photoPath);
			throw ex;
		}
		if (!result.isSuccess()) {
			storage.deleteQuietly(photoPath);
			result.orThrow();
		}

		ApplicationEntity app = applicationRepository.findById(result.newId())
				.orElseThrow(() -> new ResourceNotFoundException("Application not found"));
		String mode = paymentMode();
		return new ApplicationSubmittedResponse(app.applicationNo(), app.statusCode(), app.statusName(),
				app.unitId(), app.unitCode(), app.unitName(), app.preferredMoveIn(), app.advanceMonths(),
				app.advanceAmount(), app.advanceStatus(), mode, nextStep(mode));
	}

	@Override
	public PublicApplicationStatusResponse publicStatus(String applicationNo, String phone) {
		return PublicApplicationStatusResponse.from(requirePublic(applicationNo, phone), paymentMode());
	}

	@Override
	public PublicApplicationStatusResponse mockPay(String applicationNo, String phone) {
		if (!"MOCK".equals(paymentMode())) {
			throw new BusinessRuleException(
					"The test payment gateway is switched off. Pay through the payment gateway or ask the owner to record your payment");
		}
		PublicApplicationStatusEntity status = requirePublic(applicationNo, phone);
		paymentRepository.recordAdvance(status.id(), METHOD_OTHER, "MOCK", "MOCK-" + UUID.randomUUID(), null, null,
				null, null).orThrow();
		return PublicApplicationStatusResponse.from(requirePublic(applicationNo, phone), paymentMode());
	}

	// ======================================================== owner / admin

	@Override
	public PageResponse<ApplicationResponse> list(int page, int size, String search, Integer statusId,
			Integer unitId, String advanceStatus, LocalDate from, LocalDate to) {
		if (from != null && to != null && from.isAfter(to)) {
			throw new ValidationException("'from' date cannot be after 'to' date");
		}
		if (advanceStatus != null && !advanceStatus.isBlank() && !Set.of("NOT_PAID", "PAID", "REFUND_DUE", "REFUNDED")
				.contains(advanceStatus.trim().toUpperCase())) {
			throw new ValidationException("advanceStatus must be NOT_PAID, PAID, REFUND_DUE or REFUNDED");
		}
		PagedRows<ApplicationEntity> rows = applicationRepository.findAll(page, size, blankToNull(search), statusId,
				unitId, blankToNull(advanceStatus), from, to);
		return PageResponse.of(rows.rows().stream().map(a -> ApplicationResponse.from(a, null, null, null)).toList(),
				page, size, rows.totalRows());
	}

	@Override
	public ApplicationSummaryResponse summary() {
		return ApplicationSummaryResponse.from(applicationRepository.summary());
	}

	@Override
	public ApplicationResponse get(int applicationId) {
		ApplicationEntity app = applicationRepository.findById(applicationId)
				.orElseThrow(() -> new ResourceNotFoundException("Application not found"));
		List<OccupantResponse> occupants = applicationRepository.findOccupants(applicationId).stream()
				.map(OccupantResponse::from).toList();
		List<ApplicationDocumentResponse> documents = applicationRepository.findDocuments(applicationId).stream()
				.map(ApplicationDocumentResponse::from).toList();
		List<PaymentResponse> payments = paymentRepository.findByApplication(applicationId).stream()
				.map(PaymentResponse::from).toList();
		return ApplicationResponse.from(app, occupants, documents, payments);
	}

	@Override
	public ApplicationResponse scheduleVisit(int applicationId, ScheduleVisitRequest r, AuthUser actor) {
		applicationRepository.scheduleVisit(applicationId, r.visitAt(), blankToNull(r.note()), actor.userId())
				.orThrow();
		return get(applicationId);
	}

	@Override
	public ApprovalResponse approve(int applicationId, ApproveRequest r, AuthUser actor) {
		ProcResult result = applicationRepository
				.approve(applicationId, r.startDate(), blankToNull(r.note()), actor.userId()).orThrow();
		return new ApprovalResponse(get(applicationId), result.intOut("p_tenancy_id"), result.intOut("p_user_id"),
				result.intOut("p_rejected_others"), result.message());
	}

	@Override
	public ApplicationResponse reject(int applicationId, RejectRequest r, AuthUser actor) {
		applicationRepository.reject(applicationId, r.reason().trim(), actor.userId()).orThrow();
		return get(applicationId);
	}

	@Override
	public ApplicationResponse withdraw(int applicationId, WithdrawRequest r, AuthUser actor) {
		applicationRepository.withdraw(applicationId, blankToNull(r.note()), actor.userId()).orThrow();
		return get(applicationId);
	}

	@Override
	public ApplicationResponse recordAdvance(int applicationId, AdvancePaymentRequest r, AuthUser actor) {
		if (!MANUAL_METHODS.contains(r.methodId())) {
			throw new ValidationException("Method must be UPI (1), Cash (4), Bank transfer (5) or Other (7)");
		}
		paymentRepository.recordAdvance(applicationId, r.methodId(), null, null, blankToNull(r.referenceNo()), null,
				null, actor.userId()).orThrow();
		return get(applicationId);
	}

	@Override
	public ApplicationResponse recordRefund(int applicationId, RefundRequest r, AuthUser actor) {
		if (!MANUAL_METHODS.contains(r.methodId())) {
			throw new ValidationException("Method must be UPI (1), Cash (4), Bank transfer (5) or Other (7)");
		}
		applicationRepository.recordRefund(applicationId, r.methodId(), blankToNull(r.referenceNo()), actor.userId())
				.orThrow();
		return get(applicationId);
	}

	@Override
	public StoredFile document(int documentId) {
		ApplicationDocumentEntity doc = applicationRepository.findDocument(documentId)
				.orElseThrow(() -> new ResourceNotFoundException("Document not found"));
		return new StoredFile(storage.load(doc.filePath()), storage.contentTypeOf(doc.filePath()));
	}

	// ============================================================ helpers

	private PublicApplicationStatusEntity requirePublic(String applicationNo, String phone) {
		// the same answer for "no such application" and "wrong phone" so nothing can be guessed
		return applicationRepository.findPublicStatus(applicationNo.trim(), PhoneUtil.normalize(phone))
				.orElseThrow(() -> new ResourceNotFoundException("Application not found for this number and phone"));
	}

	/** MOCK (test gateway) or RAZORPAY, from the PAYMENT_GATEWAY setting. */
	private String paymentMode() {
		return settingRepository.findByKey("PAYMENT_GATEWAY").map(Setting::value).map(v -> v.trim().toUpperCase())
				.orElse("RAZORPAY");
	}

	private static String nextStep(String mode) {
		return "MOCK".equals(mode)
				? "Pay the advance with POST /api/public/applications/{applicationNo}/advance/mock-pay (test gateway), "
						+ "or give it to the owner, who will record it."
				: "Pay the advance through the payment gateway, or give it to the owner, who will record it.";
	}

	/** Keeps only a harmless display name for the uploaded file. */
	private static String safeFileName(String original) {
		if (original == null || original.isBlank()) {
			return "photo";
		}
		String name = original.replace('\\', '/');
		name = name.substring(name.lastIndexOf('/') + 1).replaceAll("[^A-Za-z0-9._ -]", "_");
		return name.length() > 120 ? name.substring(name.length() - 120) : name;
	}

	private static String blankToNull(String value) {
		return value == null || value.isBlank() ? null : value.trim();
	}
}
