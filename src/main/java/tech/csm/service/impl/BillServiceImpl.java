package tech.csm.service.impl;

import java.time.LocalDate;
import java.time.YearMonth;
import java.time.ZoneId;
import java.util.List;
import java.util.Set;

import org.springframework.stereotype.Service;

import tech.csm.dto.AuthUser;
import tech.csm.dto.BillItemResponse;
import tech.csm.dto.BillRequests.AddBillItemRequest;
import tech.csm.dto.BillRequests.CancelBillRequest;
import tech.csm.dto.BillRequests.CreateOrderRequest;
import tech.csm.dto.BillRequests.ManualBillRequest;
import tech.csm.dto.BillRequests.MockConfirmRequest;
import tech.csm.dto.BillRequests.RecordPaymentRequest;
import tech.csm.dto.BillResponse;
import tech.csm.dto.BillSummaryResponse;
import tech.csm.dto.DailyJobsResponse;
import tech.csm.dto.GenerateBillsResponse;
import tech.csm.dto.PageResponse;
import tech.csm.dto.PaymentOrderResponse;
import tech.csm.dto.PaymentResponse;
import tech.csm.entity.BillEntity;
import tech.csm.exception.BusinessRuleException;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.exception.ValidationException;
import tech.csm.repository.BillRepository;
import tech.csm.repository.PagedRows;
import tech.csm.repository.PaymentRepository;
import tech.csm.repository.ProcResult;
import tech.csm.service.BillService;
import tech.csm.service.PaymentGateway;
import tech.csm.util.JsonText;

@Service
public class BillServiceImpl implements BillService {

	/** Bills use the owner's local calendar, not the server's. */
	private static final ZoneId ZONE = ZoneId.of("Asia/Kolkata");
	private static final Set<String> STATUSES = Set.of("ISSUED", "PARTIALLY_PAID", "PAID", "OVERDUE",
			"PAID_FROM_ADVANCE", "CANCELLED");
	private static final Set<Integer> DEMO_METHODS = Set.of(1, 2, 3);

	private final BillRepository billRepository;
	private final PaymentRepository paymentRepository;
	private final PaymentGatewayProvider gatewayProvider;

	public BillServiceImpl(BillRepository billRepository, PaymentRepository paymentRepository,
			PaymentGatewayProvider gatewayProvider) {
		this.billRepository = billRepository;
		this.paymentRepository = paymentRepository;
		this.gatewayProvider = gatewayProvider;
	}

	// ============================================================== reads

	@Override
	public PageResponse<BillResponse> list(int page, int size, String search, String status, Integer tenancyId,
			Integer unitId, YearMonth from, YearMonth to, Integer userFilter) {
		if (status != null && !status.isBlank() && !STATUSES.contains(status.trim().toUpperCase())) {
			throw new ValidationException("status must be one of " + String.join(", ", STATUSES));
		}
		if (from != null && to != null && from.isAfter(to)) {
			throw new ValidationException("'from' month cannot be after 'to' month");
		}
		PagedRows<BillEntity> rows = billRepository.findAll(page, size, blankToNull(search), blankToNull(status),
				tenancyId, unitId, userFilter, from == null ? null : from.atDay(1),
				to == null ? null : to.atEndOfMonth());
		return PageResponse.of(rows.rows().stream().map(b -> BillResponse.from(b, null, null)).toList(), page, size,
				rows.totalRows());
	}

	@Override
	public BillResponse get(int billId, Integer userFilter) {
		BillEntity bill = billRepository.findById(billId, userFilter)
				.orElseThrow(() -> new ResourceNotFoundException("Bill not found"));
		List<BillItemResponse> items = billRepository.findItems(billId).stream().map(BillItemResponse::from).toList();
		List<PaymentResponse> payments = paymentRepository
				.findAll(1, 100, null, null, null, billId, userFilter, null, null).rows().stream()
				.map(PaymentResponse::from).toList();
		return BillResponse.from(bill, items, payments);
	}

	@Override
	public BillSummaryResponse summary(YearMonth month) {
		return BillSummaryResponse.from(billRepository.summary(month == null ? null : month.atDay(1)));
	}

	@Override
	public PageResponse<PaymentResponse> payments(int page, int size, String search, Integer statusId,
			Integer purposeId, Integer billId, LocalDate from, LocalDate to, Integer userFilter) {
		if (from != null && to != null && from.isAfter(to)) {
			throw new ValidationException("'from' date cannot be after 'to' date");
		}
		PagedRows<tech.csm.entity.PaymentEntity> rows = paymentRepository.findAll(page, size, blankToNull(search),
				statusId, purposeId, billId, userFilter, from, to);
		return PageResponse.of(rows.rows().stream().map(PaymentResponse::from).toList(), page, size,
				rows.totalRows());
	}

	// ============================================================= owner

	@Override
	public GenerateBillsResponse generate(YearMonth month, AuthUser actor) {
		YearMonth target = month == null ? YearMonth.now(ZONE) : month;
		ProcResult result = billRepository.generate(LocalDate.now(ZONE), target.atDay(1), actor.userId()).orThrow();
		return new GenerateBillsResponse(target.atDay(1), result.intOut("p_created"),
				result.intOut("p_skipped_existing"), result.intOut("p_from_advance"), result.message());
	}

	@Override
	public BillResponse createManual(ManualBillRequest r, AuthUser actor) {
		Integer id = billRepository.createManual(r.tenancyId(), "BILL", r.billDate(), r.dueDate(),
				JsonText.of(r.items()), blankToNull(r.notes()), actor.userId()).orThrow().newId();
		return get(id, null);
	}

	@Override
	public BillResponse addItem(int billId, AddBillItemRequest r, AuthUser actor) {
		billRepository.addItem(billId, r.typeId(), r.description().trim(), r.amount(), actor.userId()).orThrow();
		return get(billId, null);
	}

	@Override
	public BillResponse cancel(int billId, CancelBillRequest r, AuthUser actor) {
		billRepository.cancel(billId, r.reason().trim(), actor.userId()).orThrow();
		return get(billId, null);
	}

	@Override
	public BillResponse recordPayment(int billId, RecordPaymentRequest r, AuthUser actor) {
		billRepository.recordPayment(billId, r.amount(), r.methodId(), blankToNull(r.referenceNo()), r.paidOn(),
				actor.userId()).orThrow();
		return get(billId, null);
	}

	// ============================================================ tenant

	@Override
	public PaymentOrderResponse createOrder(int billId, CreateOrderRequest r, AuthUser tenant) {
		PaymentGateway gateway = gatewayProvider.current();
		BillResponse bill = get(billId, tenant.userId());
		String orderId = gateway.createOrder(r == null ? null : r.amount(), bill.billNo());
		ProcResult result = paymentRepository
				.createOrder(billId, r == null ? null : r.amount(), gateway.code(), orderId, tenant.userId())
				.orThrow();
		String next = gateway.isDemo()
				? "DEMO payment: no real money moves. Finish it with POST /api/my/payments/" + result.intOut("p_payment_id")
						+ "/mock-confirm (success true or false)."
				: "Complete the payment in the gateway checkout.";
		return new PaymentOrderResponse(result.intOut("p_payment_id"), orderId, gateway.code(), gateway.isDemo(),
				result.decimalOut("p_order_amount"), bill.billNo(), next);
	}

	@Override
	public BillResponse confirmMock(int paymentId, MockConfirmRequest r, AuthUser tenant) {
		PaymentGateway gateway = gatewayProvider.current();
		if (!gateway.isDemo()) {
			throw new BusinessRuleException("The demo checkout is switched off");
		}
		if (r.methodId() != null && !DEMO_METHODS.contains(r.methodId())) {
			throw new ValidationException("methodId must be 1 (UPI), 2 (Card) or 3 (Net banking)");
		}
		boolean success = Boolean.TRUE.equals(r.success());
		ProcResult result = paymentRepository.confirm(paymentId, success, r.methodId() == null ? 1 : r.methodId(),
				success ? "MOCK-PAY-" + paymentId : null, null,
				"{\"demo\":true,\"success\":" + success + "}", tenant.userId()).orThrow();
		return get(result.intOut("p_bill_id"), tenant.userId());
	}

	// =========================================================== nightly

	@Override
	public DailyJobsResponse runDailyJobs() {
		LocalDate today = LocalDate.now(ZONE);
		ProcResult generated = billRepository.generate(today, null, null).orThrow();
		ProcResult overdue = billRepository.markOverdue(today).orThrow();
		ProcResult reminders = billRepository.queueReminders(today).orThrow();
		return new DailyJobsResponse(today, generated.intOut("p_created"), generated.intOut("p_skipped_existing"),
				generated.intOut("p_from_advance"), overdue.intOut("p_updated"), reminders.intOut("p_queued"));
	}

	private static String blankToNull(String value) {
		return value == null || value.isBlank() ? null : value.trim();
	}
}
