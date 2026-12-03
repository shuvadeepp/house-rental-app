package tech.csm.service;

import java.util.List;

import tech.csm.dto.AuthUser;
import tech.csm.dto.ContentPageRequests.SavePageRequest;
import tech.csm.dto.ContentPageResponse;
import tech.csm.dto.PageAcknowledgementsResponse;

public interface ContentPageService {

	/** Owner/admin: every current page, also unpublished ones, with how many tenants acknowledged each. */
	List<ContentPageResponse> list();

	/** One version (null = current) with its text. Owner/admin see unpublished pages and old versions. */
	ContentPageResponse get(String slug, Integer version);

	List<ContentPageResponse> versions(String slug);

	ContentPageResponse save(String slug, SavePageRequest request, AuthUser owner);

	PageAcknowledgementsResponse acknowledgements(String slug);

	// ------------------------------------------------------------------- tenant

	/** The published pages with whether this tenant acknowledged each. */
	List<ContentPageResponse> myPages(int userId);

	ContentPageResponse myPage(String slug, int userId);

	ContentPageResponse acknowledge(String slug, int userId);

	// ------------------------------------------------------------------- public

	/** The current published version of a page (no login). */
	ContentPageResponse publicPage(String slug);
}
