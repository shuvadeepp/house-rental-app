package tech.csm.controller;

import java.util.List;

import org.springframework.core.io.Resource;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import tech.csm.dto.AgreementResponse;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.service.AgreementService;
import tech.csm.util.ClientInfo;

/** The tenant's own agreement. A tenant can never see or accept anyone else's. */
@RestController
@RequestMapping("/api/my/agreement")
@Tag(name = "My agreement (tenant)", description = "A tenant reads, downloads and accepts their own rent agreement")
public class MyAgreementController {

	private final AgreementService agreementService;

	public MyAgreementController(AgreementService agreementService) {
		this.agreementService = agreementService;
	}

	@GetMapping
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "My current agreement with its text. accepted=false means I still have to accept it (404 if the owner has not made it yet)")
	public ResponseEntity<ApiResponse<AgreementResponse>> mine(@AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse.ok(agreementService.mine(tenant.userId())));
	}

	@GetMapping("/versions")
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "All versions of my agreement, newest first (without the text)")
	public ResponseEntity<ApiResponse<List<AgreementResponse>>> versions(@AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse.ok(agreementService.myVersions(tenant.userId())));
	}

	@GetMapping("/{id}")
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "One version of my agreement with its text (404 if it is not mine)")
	public ResponseEntity<ApiResponse<AgreementResponse>> version(@PathVariable int id,
			@AuthenticationPrincipal AuthUser tenant) {
		return ResponseEntity.ok(ApiResponse.ok(agreementService.myVersion(id, tenant.userId())));
	}

	@PostMapping("/{id}/accept")
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "Accept the CURRENT version of my agreement (once). The time and my IP address are kept. An old version cannot be accepted")
	public ResponseEntity<ApiResponse<AgreementResponse>> accept(@PathVariable int id,
			@AuthenticationPrincipal AuthUser tenant, HttpServletRequest http) {
		return ResponseEntity.ok(ApiResponse.ok("Agreement accepted",
				agreementService.accept(id, tenant, ClientInfo.ip(http))));
	}

	@GetMapping("/{id}/pdf")
	@PreAuthorize("hasRole('TENANT')")
	@Operation(summary = "My agreement as a PDF (needs a token, so fetch it as a blob)")
	public ResponseEntity<Resource> pdf(@PathVariable int id, @AuthenticationPrincipal AuthUser tenant) {
		return AgreementController.pdfResponse(agreementService.myPdf(id, tenant.userId()));
	}
}
