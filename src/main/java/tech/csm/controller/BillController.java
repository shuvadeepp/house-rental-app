package tech.csm.controller;

import java.time.YearMonth;

import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.BillRequests.AddBillItemRequest;
import tech.csm.dto.BillRequests.CancelBillRequest;
import tech.csm.dto.BillRequests.GenerateBillsRequest;
import tech.csm.dto.BillRequests.ManualBillRequest;
import tech.csm.dto.BillRequests.RecordPaymentRequest;
import tech.csm.dto.BillResponse;
import tech.csm.dto.BillSummaryResponse;
import tech.csm.dto.DailyJobsResponse;
import tech.csm.dto.GenerateBillsResponse;
import tech.csm.dto.PageResponse;
import tech.csm.service.BillService;

/** Owner / admin screens for bills. Admin can read; only the owner changes things. */
@RestController
@RequestMapping("/api/bills")
@Tag(name = "Bills", description = "Monthly bills, one-off bills and manual payments (owner/admin)")
public class BillController {

	private final BillService billService;

	public BillController(BillService billService) {
		this.billService = billService;
	}

	@GetMapping
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Paged list. status: ISSUED, PARTIALLY_PAID, PAID, OVERDUE, PAID_FROM_ADVANCE, CANCELLED. from/to are months like 2026-12")
	public ResponseEntity<ApiResponse<PageResponse<BillResponse>>> list(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "20") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(required = false) String search, @RequestParam(required = false) String status,
			@RequestParam(required = false) Integer tenancyId, @RequestParam(required = false) Integer unitId,
			@RequestParam(required = false) @DateTimeFormat(pattern = "yyyy-MM") YearMonth from,
			@RequestParam(required = false) @DateTimeFormat(pattern = "yyyy-MM") YearMonth to) {
		return ResponseEntity
				.ok(ApiResponse.ok(billService.list(page, size, search, status, tenancyId, unitId, from, to, null)));
	}

	@GetMapping("/summary")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "Dashboard numbers for a month (default: this month): billed, due, collected, from advance, overdue")
	public ResponseEntity<ApiResponse<BillSummaryResponse>> summary(
			@RequestParam(required = false) @DateTimeFormat(pattern = "yyyy-MM") YearMonth month) {
		return ResponseEntity.ok(ApiResponse.ok(billService.summary(month)));
	}

	@GetMapping("/{id}")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "One bill with its items and payments")
	public ResponseEntity<ApiResponse<BillResponse>> get(@PathVariable int id) {
		return ResponseEntity.ok(ApiResponse.ok(billService.get(id, null)));
	}

	@PostMapping("/generate")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Create the bills of a month (default: this month) for every tenancy. Safe to repeat: a month already billed is skipped")
	public ResponseEntity<ApiResponse<GenerateBillsResponse>> generate(
			@RequestBody(required = false) GenerateBillsRequest request, @AuthenticationPrincipal AuthUser actor) {
		GenerateBillsResponse result = billService.generate(request == null ? null : request.month(), actor);
		return ResponseEntity.ok(ApiResponse.ok(result.message(), result));
	}

	@PostMapping("/manual")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "A one-off bill for a live tenancy (pro-rated rent, electricity...). The bill date must not be the 1st of a month")
	public ResponseEntity<ApiResponse<BillResponse>> createManual(@Valid @RequestBody ManualBillRequest request,
			@AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.status(HttpStatus.CREATED)
				.body(ApiResponse.ok("Bill created", billService.createManual(request, actor)));
	}

	@PostMapping("/{id}/items")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Add electricity, water, damage, adjustment (may be negative) or other to an unpaid bill")
	public ResponseEntity<ApiResponse<BillResponse>> addItem(@PathVariable int id,
			@Valid @RequestBody AddBillItemRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Item added", billService.addItem(id, request, actor)));
	}

	@PostMapping("/{id}/cancel")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Cancel a bill that has nothing paid on it")
	public ResponseEntity<ApiResponse<BillResponse>> cancel(@PathVariable int id,
			@Valid @RequestBody CancelBillRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Bill cancelled", billService.cancel(id, request, actor)));
	}

	@PostMapping("/{id}/payments")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Record cash / UPI / bank transfer received. Part payment is allowed; it can never exceed what is due")
	public ResponseEntity<ApiResponse<BillResponse>> recordPayment(@PathVariable int id,
			@Valid @RequestBody RecordPaymentRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Payment recorded", billService.recordPayment(id, request, actor)));
	}

	@PostMapping("/jobs/run")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Run the nightly job now: bill the months that are due, mark overdue, queue reminders. Safe to repeat")
	public ResponseEntity<ApiResponse<DailyJobsResponse>> runJobs() {
		return ResponseEntity.ok(ApiResponse.ok("Daily jobs finished", billService.runDailyJobs()));
	}
}
