package tech.csm.controller;

import java.util.List;

import org.springframework.core.io.Resource;
import org.springframework.http.CacheControl;
import org.springframework.http.ContentDisposition;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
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
import tech.csm.dto.AgreementRequests.GenerateAgreementRequest;
import tech.csm.dto.AgreementRequests.SaveAgreementRequest;
import tech.csm.dto.AgreementResponse;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.service.AgreementService;
import tech.csm.service.AgreementService.PdfFile;

@RestController
@RequestMapping("/api/agreements")
@Tag(name = "Agreements", description = "The rent agreement of each tenancy: versions, text, PDF (owner/admin)")
public class AgreementController {

	private final AgreementService agreementService;

	public AgreementController(AgreementService agreementService) {
		this.agreementService = agreementService;
	}

	@GetMapping
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "All versions of one tenancy's agreement, newest first (without the text). The one with current=true is what the tenant has to accept")
	public ResponseEntity<ApiResponse<List<AgreementResponse>>> versions(@RequestParam int tenancyId) {
		return ResponseEntity.ok(ApiResponse.ok(agreementService.versions(tenancyId)));
	}

	@GetMapping("/{id}")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "One version with its text, who accepted it and when")
	public ResponseEntity<ApiResponse<AgreementResponse>> get(@PathVariable int id) {
		return ResponseEntity.ok(ApiResponse.ok(agreementService.get(id)));
	}

	@PostMapping("/generate")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Make the next version of a tenancy's agreement from a template (default if templateId is left out). The placeholders are filled with the tenancy's own numbers and the tenant is told")
	public ResponseEntity<ApiResponse<AgreementResponse>> generate(@Valid @RequestBody GenerateAgreementRequest request,
			@AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.status(HttpStatus.CREATED)
				.body(ApiResponse.ok("Agreement made", agreementService.generate(request, owner)));
	}

	@PostMapping
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Make the next version of a tenancy's agreement with your own text. The old version is retired and the tenant has to accept the new one")
	public ResponseEntity<ApiResponse<AgreementResponse>> save(@Valid @RequestBody SaveAgreementRequest request,
			@AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.status(HttpStatus.CREATED)
				.body(ApiResponse.ok("Agreement saved", agreementService.saveVersion(request, owner)));
	}

	@GetMapping("/{id}/pdf")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "The agreement as a PDF (needs a token, so fetch it as a blob)")
	public ResponseEntity<Resource> pdf(@PathVariable int id) {
		return pdfResponse(agreementService.pdf(id));
	}

	static ResponseEntity<Resource> pdfResponse(PdfFile file) {
		return ResponseEntity.ok().contentType(MediaType.APPLICATION_PDF).cacheControl(CacheControl.noStore())
				.header("X-Content-Type-Options", "nosniff")
				.header(HttpHeaders.CONTENT_DISPOSITION,
						ContentDisposition.attachment().filename(file.fileName()).build().toString())
				.body(file.resource());
	}
}
