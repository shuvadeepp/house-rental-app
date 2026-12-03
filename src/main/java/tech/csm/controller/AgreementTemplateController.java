package tech.csm.controller;

import java.util.List;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import tech.csm.dto.AgreementRequests.CreateTemplateRequest;
import tech.csm.dto.AgreementRequests.TemplateRequest;
import tech.csm.dto.AgreementTemplateResponse;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.service.AgreementService;

@RestController
@RequestMapping("/api/agreement-templates")
@Tag(name = "Agreement templates", description = "The wording of the rent agreement, edited by the owner")
public class AgreementTemplateController {

	private final AgreementService agreementService;

	public AgreementTemplateController(AgreementService agreementService) {
		this.agreementService = agreementService;
	}

	@GetMapping
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "All templates, the default first. Deleted ones only with includeInactive=true")
	public ResponseEntity<ApiResponse<List<AgreementTemplateResponse>>> list(
			@RequestParam(defaultValue = "false") boolean includeInactive) {
		return ResponseEntity.ok(ApiResponse.ok(agreementService.templates(includeInactive)));
	}

	@GetMapping("/{id}")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "One template with its text. Placeholders: [owner_name] [tenant_name] [tenant_phone] [unit] [unit_code] [start_date] [end_date] [rent] [maintenance] [advance] [advance_months] [deposit] [due_day] [billing_day]")
	public ResponseEntity<ApiResponse<AgreementTemplateResponse>> get(@PathVariable int id) {
		return ResponseEntity.ok(ApiResponse.ok(agreementService.template(id)));
	}

	@PostMapping
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Create a template. The first one (or makeDefault=true) becomes the default")
	public ResponseEntity<ApiResponse<AgreementTemplateResponse>> create(
			@Valid @RequestBody CreateTemplateRequest request, @AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.status(HttpStatus.CREATED)
				.body(ApiResponse.ok("Template created", agreementService.createTemplate(request, owner)));
	}

	@PutMapping("/{id}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Edit a template. The version goes up when the text changes. Agreements already made from it are NOT changed")
	public ResponseEntity<ApiResponse<AgreementTemplateResponse>> update(@PathVariable int id,
			@Valid @RequestBody TemplateRequest request, @AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.ok(ApiResponse.ok("Template updated", agreementService.updateTemplate(id, request, owner)));
	}

	@PostMapping("/{id}/default")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Make this the default template (used when a new agreement is made without choosing one)")
	public ResponseEntity<ApiResponse<AgreementTemplateResponse>> makeDefault(@PathVariable int id,
			@AuthenticationPrincipal AuthUser owner) {
		return ResponseEntity.ok(ApiResponse.ok("Default template changed", agreementService.makeDefault(id, owner)));
	}

	@DeleteMapping("/{id}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Delete (hide) a template. The default one cannot be deleted. Agreements already made are kept")
	public ResponseEntity<ApiResponse<Void>> delete(@PathVariable int id, @AuthenticationPrincipal AuthUser owner) {
		agreementService.deleteTemplate(id, owner);
		return ResponseEntity.ok(ApiResponse.ok("Template deleted"));
	}
}
