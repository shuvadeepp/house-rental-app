package tech.csm.service.impl;

import java.util.List;
import java.util.Locale;

import org.springframework.core.io.Resource;
import org.springframework.stereotype.Service;

import tech.csm.dto.AgreementRequests.CreateTemplateRequest;
import tech.csm.dto.AgreementRequests.GenerateAgreementRequest;
import tech.csm.dto.AgreementRequests.SaveAgreementRequest;
import tech.csm.dto.AgreementRequests.TemplateRequest;
import tech.csm.dto.AgreementResponse;
import tech.csm.dto.AgreementTemplateResponse;
import tech.csm.dto.AuthUser;
import tech.csm.entity.AgreementVersionEntity;
import tech.csm.entity.TenancyEntity;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.repository.AgreementRepository;
import tech.csm.repository.TenancyRepository;
import tech.csm.service.AgreementService;
import tech.csm.service.FileStorageService;

@Service
public class AgreementServiceImpl implements AgreementService {

	private final AgreementRepository agreementRepository;
	private final TenancyRepository tenancyRepository;
	private final FileStorageService storage;
	private final AgreementPdfBuilder pdfBuilder;

	public AgreementServiceImpl(AgreementRepository agreementRepository, TenancyRepository tenancyRepository,
			FileStorageService storage, AgreementPdfBuilder pdfBuilder) {
		this.agreementRepository = agreementRepository;
		this.tenancyRepository = tenancyRepository;
		this.storage = storage;
		this.pdfBuilder = pdfBuilder;
	}

	// ============================================================== templates

	@Override
	public List<AgreementTemplateResponse> templates(boolean includeInactive) {
		return agreementRepository.findTemplates(includeInactive).stream().map(AgreementTemplateResponse::from)
				.toList();
	}

	@Override
	public AgreementTemplateResponse template(int templateId) {
		return agreementRepository.findTemplate(templateId).map(AgreementTemplateResponse::from)
				.orElseThrow(() -> new ResourceNotFoundException("Template not found"));
	}

	@Override
	public AgreementTemplateResponse createTemplate(CreateTemplateRequest request, AuthUser owner) {
		Integer id = agreementRepository.createTemplate(request.name().trim(), request.body().trim(),
				Boolean.TRUE.equals(request.makeDefault()), owner.userId()).orThrow().newId();
		return template(id);
	}

	@Override
	public AgreementTemplateResponse updateTemplate(int templateId, TemplateRequest request, AuthUser owner) {
		agreementRepository.updateTemplate(templateId, request.name().trim(), request.body().trim(), owner.userId())
				.orThrow();
		return template(templateId);
	}

	@Override
	public AgreementTemplateResponse makeDefault(int templateId, AuthUser owner) {
		agreementRepository.setDefaultTemplate(templateId, owner.userId()).orThrow();
		return template(templateId);
	}

	@Override
	public void deleteTemplate(int templateId, AuthUser owner) {
		agreementRepository.deleteTemplate(templateId, owner.userId()).orThrow();
	}

	// ======================================================== owner: agreements

	@Override
	public List<AgreementResponse> versions(int tenancyId) {
		if (tenancyRepository.findById(tenancyId, null).isEmpty()) {
			throw new ResourceNotFoundException("Tenancy not found");
		}
		return agreementRepository.findByTenancy(tenancyId, null).stream().map(v -> AgreementResponse.from(v, false))
				.toList();
	}

	@Override
	public AgreementResponse get(int versionId) {
		return AgreementResponse.from(require(versionId, null), false);
	}

	@Override
	public AgreementResponse generate(GenerateAgreementRequest request, AuthUser owner) {
		Integer id = agreementRepository.generate(request.tenancyId(), request.templateId(), blankToNull(request.note()),
				owner.userId()).orThrow().newId();
		return get(id);
	}

	@Override
	public AgreementResponse saveVersion(SaveAgreementRequest request, AuthUser owner) {
		Integer id = agreementRepository.saveVersion(request.tenancyId(), request.body().trim(),
				blankToNull(request.note()), owner.userId()).orThrow().newId();
		return get(id);
	}

	@Override
	public PdfFile pdf(int versionId) {
		return pdfOf(require(versionId, null));
	}

	// ================================================================= tenant

	@Override
	public AgreementResponse mine(int userId) {
		AgreementVersionEntity current = agreementRepository.findCurrentFor(userId)
				.orElseThrow(() -> new ResourceNotFoundException("The owner has not prepared your agreement yet"));
		return AgreementResponse.from(current, true);
	}

	@Override
	public List<AgreementResponse> myVersions(int userId) {
		TenancyEntity tenancy = tenancyRepository.findAll(1, 1, null, null, null, userId, null).rows().stream()
				.findFirst().orElseThrow(() -> new ResourceNotFoundException("You do not have a tenancy yet"));
		return agreementRepository.findByTenancy(tenancy.id(), userId).stream()
				.map(v -> AgreementResponse.from(v, true)).toList();
	}

	@Override
	public AgreementResponse myVersion(int versionId, int userId) {
		return AgreementResponse.from(require(versionId, userId), true);
	}

	@Override
	public AgreementResponse accept(int versionId, AuthUser tenant, String ip) {
		agreementRepository.accept(versionId, tenant.userId(), ip).orThrow();
		return AgreementResponse.from(require(versionId, tenant.userId()), true);
	}

	@Override
	public PdfFile myPdf(int versionId, int userId) {
		return pdfOf(require(versionId, userId));
	}

	// ================================================================ helpers

	private AgreementVersionEntity require(int versionId, Integer userFilter) {
		return agreementRepository.findById(versionId, userFilter)
				.orElseThrow(() -> new ResourceNotFoundException("Agreement not found"));
	}

	/** Streams the stored PDF, making it first when this version has none (or its file went missing). */
	private PdfFile pdfOf(AgreementVersionEntity v) {
		Resource resource = null;
		if (v.pdfPath() != null) {
			try {
				resource = storage.load(v.pdfPath());
			} catch (ResourceNotFoundException ex) {
				resource = null;
			}
		}
		if (resource == null) {
			String path = storage.storeBytes(pdfBuilder.build(v), "agreements/" + v.tenancyId() + "/v" + v.versionNo() + ".pdf");
			agreementRepository.setPdf(v.id(), path).orThrow();
			resource = storage.load(path);
		}
		String unit = v.unitCode() == null ? "unit" : v.unitCode().toLowerCase(Locale.ROOT).replaceAll("[^a-z0-9]+", "-");
		return new PdfFile(resource, "agreement-" + unit + "-v" + v.versionNo() + ".pdf");
	}

	private static String blankToNull(String value) {
		return value == null || value.isBlank() ? null : value.trim();
	}
}
