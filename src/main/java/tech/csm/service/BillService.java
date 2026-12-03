package tech.csm.service;

import java.time.LocalDate;
import java.time.YearMonth;

import tech.csm.dto.AuthUser;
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

/**
 * Bills and bill payments. Methods that take {@code userFilter} serve both roles: owner/admin pass null
 * and see everything, a tenant passes their OWN user id and can only see their own bills and payments.
 */
public interface BillService {

	PageResponse<BillResponse> list(int page, int size, String search, String status, Integer tenancyId,
			Integer unitId, YearMonth from, YearMonth to, Integer userFilter);

	/** One bill with its items and payments. 404 when it does not exist or is not the tenant's. */
	BillResponse get(int billId, Integer userFilter);

	BillSummaryResponse summary(YearMonth month);

	PageResponse<PaymentResponse> payments(int page, int size, String search, Integer statusId, Integer purposeId,
			Integer billId, LocalDate from, LocalDate to, Integer userFilter);

	// ---- owner
	GenerateBillsResponse generate(YearMonth month, AuthUser actor);

	BillResponse createManual(ManualBillRequest request, AuthUser actor);

	BillResponse addItem(int billId, AddBillItemRequest request, AuthUser actor);

	BillResponse cancel(int billId, CancelBillRequest request, AuthUser actor);

	/** The owner records cash / UPI / bank transfer received. Part payments are allowed. */
	BillResponse recordPayment(int billId, RecordPaymentRequest request, AuthUser actor);

	// ---- tenant, online (demo gateway for now)
	PaymentOrderResponse createOrder(int billId, CreateOrderRequest request, AuthUser tenant);

	/** Ends the DEMO checkout: success or failure of the order. Returns the bill as it is now. */
	BillResponse confirmMock(int paymentId, MockConfirmRequest request, AuthUser tenant);

	// ---- nightly job
	/** Bills due months, marks overdue, queues reminders. Safe to run many times. */
	DailyJobsResponse runDailyJobs();
}
