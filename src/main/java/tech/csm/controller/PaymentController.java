package tech.csm.controller;

import java.time.LocalDate;

import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.PageResponse;
import tech.csm.dto.PaymentResponse;
import tech.csm.service.BillService;

/** Payment history for the owner and admin: rent, advances and refunds. */
@RestController
@RequestMapping("/api/payments")
@Tag(name = "Payments", description = "Payment history (owner/admin)")
public class PaymentController {

	private final BillService billService;

	public PaymentController(BillService billService) {
		this.billService = billService;
	}

	@GetMapping
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "All payments, newest first. Filter by status (1 Pending, 2 Success, 3 Failed, 4 Refunded), purpose (1 Rent, 2 Advance, 3 Refund), bill, dates, text")
	public ResponseEntity<ApiResponse<PageResponse<PaymentResponse>>> list(
			@RequestParam(defaultValue = "1") @Min(value = 1, message = "page must be at least 1") int page,
			@RequestParam(defaultValue = "20") @Min(value = 1, message = "size must be at least 1") @Max(value = 100, message = "size must be at most 100") int size,
			@RequestParam(required = false) String search, @RequestParam(required = false) Integer statusId,
			@RequestParam(required = false) Integer purposeId, @RequestParam(required = false) Integer billId,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
			@RequestParam(required = false) @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
		return ResponseEntity.ok(ApiResponse
				.ok(billService.payments(page, size, search, statusId, purposeId, billId, from, to, null)));
	}
}
