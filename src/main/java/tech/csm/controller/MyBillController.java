package tech.csm.controller;

import java.time.LocalDate;
import java.time.YearMonth;

import org.springframework.format.annotation.DateTimeFormat;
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
import tech.csm.dto.BillRequests.CreateOrderRequest;
import tech.csm.dto.BillRequests.MockConfirmRequest;
import tech.csm.dto.BillResponse;
import tech.csm.dto.PageResponse;
import tech.csm.dto.PaymentOrderResponse;
import tech.csm.dto.PaymentResponse;
import tech.csm.service.BillService;

/** The tenant's own bills and payments. A tenant can never see anyone else's. */
@RestController
@RequestMapping("/api/my")
@Tag(name = "My rent (tenant)", description = "A tenant's own bills, online payment (demo gateway) and payment history")
public class MyBillController {

	private final BillService billService;

	public MyBillController(BillService billService) {
		this.billService = billService;
	}

	@GetMapping("/bills")
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "My bills, newest first. status: ISSUED, PARTIALLY_PAID, PAID, OVERDUE, PAID_FROM_ADVANCE, CANCELLED")
	public ResponseEntity<ApiResponse<PageResponse<BillResponse>>> bills(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "12") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(required = false) String status,
			@RequestParam(required = false) @DateTimeFormat(pattern = "yyyy-MM") YearMonth from,
			@RequestParam(required = false) @DateTimeFormat(pattern = "yyyy-MM") YearMonth to,
			@AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse
				.ok(billService.list(page, size, null, status, null, null, from, to, tenant.userId())));
	}

	@GetMapping("/bills/{id}")
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "One of my bills with its items and payments (404 if it is not mine)")
	public ResponseEntity<ApiResponse<BillResponse>> bill(@PathVariable int id,
			@AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse.ok(billService.get(id, tenant.userId())));
	}

	@PostMapping("/bills/{id}/pay")
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "Start an online payment. Leave the amount out to pay everything due; part payment is allowed. DEMO gateway for now")
	public ResponseEntity<ApiResponse<PaymentOrderResponse>> pay(@PathVariable int id,
			@Valid @RequestBody(required = false) CreateOrderRequest request, @AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse.ok("Payment started", billService.createOrder(id, request, tenant)));
	}

	@PostMapping("/payments/{paymentId}/mock-confirm")
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "DEMO checkout: finish the payment with success true (paid) or false (failed / cancelled)")
	public ResponseEntity<ApiResponse<BillResponse>> mockConfirm(@PathVariable int paymentId,
			@Valid @RequestBody MockConfirmRequest request, @AuthenticationPrincipal AuthUser tenant) {
		BillResponse bill = billService.confirmMock(paymentId, request, tenant);
		return ResponseEntity.ok(ApiResponse.ok(
				Boolean.TRUE.equals(request.success()) ? "Payment received (demo)" : "Payment marked as failed (demo)", bill));
	}

	@GetMapping("/payments")
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "My payment history, newest first")
	public ResponseEntity<ApiResponse<PageResponse<PaymentResponse>>> payments(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "20") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(required = false) Integer statusId, @RequestParam(required = false) Integer billId,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
			@AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse
				.ok(billService.payments(page, size, null, statusId, null, billId, from, to, tenant.userId())));
	}
}
