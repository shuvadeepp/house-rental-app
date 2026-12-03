package tech.csm.controller;

import java.util.List;
import java.util.Map;

import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import tech.csm.dto.ApiResponse;
import tech.csm.dto.AuthUser;
import tech.csm.dto.SettingRequests.UpdateSettingRequest;
import tech.csm.dto.SettingResponse;
import tech.csm.service.SettingService;

@RestController
@RequestMapping("/api/settings")
@Tag(name = "Settings", description = "Business settings such as advance months and notice months")
public class SettingController {

	private final SettingService settingService;

	public SettingController(SettingService settingService) {
		this.settingService = settingService;
	}

	@GetMapping("/public")
	@Operation(summary = "Settings safe to show without login (property name, advance months, ...)")
	public ResponseEntity<ApiResponse<Map<String, String>>> publicSettings() {
		return ResponseEntity.ok(ApiResponse.ok(settingService.publicSettings()));
	}

	@GetMapping
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "All settings")
	public ResponseEntity<ApiResponse<List<SettingResponse>>> list() {
		return ResponseEntity.ok(ApiResponse.ok(settingService.list()));
	}

	@GetMapping("/{key}")
	@PreAuthorize("hasAnyRole('OWNER','ADMIN')")
	@Operation(summary = "One setting by key, e.g. ADVANCE_MONTHS")
	public ResponseEntity<ApiResponse<SettingResponse>> get(@PathVariable String key) {
		return ResponseEntity.ok(ApiResponse.ok(settingService.get(key)));
	}

	@PutMapping("/{key}")
	@PreAuthorize("hasRole('OWNER')")
	@Operation(summary = "Owner changes a setting. The value is validated per key.")
	public ResponseEntity<ApiResponse<SettingResponse>> update(@PathVariable String key,
			@Valid @RequestBody UpdateSettingRequest request, @AuthenticationPrincipal AuthUser actor) {
		return ResponseEntity.ok(ApiResponse.ok("Setting updated", settingService.update(key, request.value(), actor)));
	}
}
