package tech.csm.service;

import java.util.List;

import org.springframework.core.io.Resource;

import tech.csm.dto.AgreementRequests.CreateTemplateRequest;
import tech.csm.dto.AgreementRequests.GenerateAgreementRequest;
import tech.csm.dto.AgreementRequests.SaveAgreementRequest;
import tech.csm.dto.AgreementRequests.TemplateRequest;
import tech.csm.dto.AgreementResponse;
import tech.csm.dto.AgreementTemplateResponse;
import tech.csm.dto.AuthUser;

public interface AgreementService {

	record PdfFile(Resource resource, String fileName) {
	}

	// ------------------------------------------------------------- templates (owner/admin)

	List<AgreementTemplateResponse> templates(boolean includeInactive);

	AgreementTemplateResponse template(int templateId);

	AgreementTemplateResponse createTemplate(CreateTemplateRequest request, AuthUser owner);

	AgreementTemplateResponse updateTemplate(int templateId, TemplateRequest request, AuthUser owner);

	AgreementTemplateResponse makeDefault(int templateId, AuthUser owner);

	void deleteTemplate(int templateId, AuthUser owner);

	// ------------------------------------------------- agreements of a tenancy (owner/admin)

	/** All versions of a tenancy, newest first, without the text. */
	List<AgreementResponse> versions(int tenancyId);

	/** One version with its text. */
	AgreementResponse get(int versionId);

	AgreementResponse generate(GenerateAgreementRequest request, AuthUser owner);

	AgreementResponse saveVersion(SaveAgreementRequest request, AuthUser owner);

	PdfFile pdf(int versionId);

	// ------------------------------------------------------------------- tenant

	/** The current agreement of the tenant's own tenancy (404 if the owner has not made one yet). */
	AgreementResponse mine(int userId);

	List<AgreementResponse> myVersions(int userId);

	AgreementResponse myVersion(int versionId, int userId);

	AgreementResponse accept(int versionId, AuthUser tenant, String ip);

	PdfFile myPdf(int versionId, int userId);
}
