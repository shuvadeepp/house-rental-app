package tech.csm.controller;

import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Pattern;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.ApplicationRequests.MockPayRequest;
import tech.csm.dto.ApplicationRequests.SubmitApplicationRequest;
import tech.csm.dto.ApplicationSubmittedResponse;
import tech.csm.dto.AuthRequests;
import tech.csm.dto.PublicApplicationStatusResponse;
import tech.csm.service.ApplicationService;

/** Rental applications for visitors who have no account. */
@RestController
@RequestMapping("/api/public/applications")
@Tag(name = "Public applications", description = "Apply for a unit, check the status, pay the advance (no login)")
public class PublicApplicationController {

	private static final String NO_REGEX = "^[A-Za-z0-9-]{6,30}$";

	private final ApplicationService applicationService;

	public PublicApplicationController(ApplicationService applicationService) {
		this.applicationService = applicationService;
	}

	@PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
	@Operation(summary = "Submit an application. Multipart: part 'data' = JSON (application/json), part 'photo' = passport-size image (jpg/png/webp, max 5 MB; a camera capture works the same)")
	public ResponseEntity<ApiResponse<ApplicationSubmittedResponse>> submit(
			@RequestPart("data") @Valid SubmitApplicationRequest data, @RequestPart("photo") MultipartFile photo) {
		return ResponseEntity.status(HttpStatus.CREATED)
				.body(ApiResponse.ok("Application submitted", applicationService.submit(data, photo)));
	}

	@GetMapping("/{applicationNo}")
	@Operation(summary = "Status of your application. You need the application number and the phone you applied with")
	public ResponseEntity<ApiResponse<PublicApplicationStatusResponse>> status(
			@PathVariable @Pattern(regexp = NO_REGEX, message = "Application number is not valid") String applicationNo,
			@RequestParam @Pattern(regexp = AuthRequests.PHONE_REGEX, message = AuthRequests.PHONE_MESSAGE) String phone) {
		return ResponseEntity.ok(ApiResponse.ok(applicationService.publicStatus(applicationNo, phone)));
	}

	@PostMapping("/{applicationNo}/advance/mock-pay")
	@Operation(summary = "TEST GATEWAY ONLY (setting PAYMENT_GATEWAY = MOCK): pay the locked advance without a real payment")
	public ResponseEntity<ApiResponse<PublicApplicationStatusResponse>> mockPay(
			@PathVariable @Pattern(regexp = NO_REGEX, message = "Application number is not valid") String applicationNo,
			@Valid @RequestBody MockPayRequest request) {
		return ResponseEntity.ok(ApiResponse.ok("Advance paid (test gateway)",
				applicationService.mockPay(applicationNo, request.phone())));
	}
}
