package tech.csm.service.impl;

import java.util.List;
import java.util.Locale;

import org.springframework.stereotype.Service;

import tech.csm.dto.AuthUser;
import tech.csm.dto.ContentPageRequests.SavePageRequest;
import tech.csm.dto.ContentPageResponse;
import tech.csm.dto.PageAcknowledgementsResponse;
import tech.csm.entity.ContentPageEntity;
import tech.csm.entity.PageAckEntity;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.exception.ValidationException;
import tech.csm.repository.ContentPageRepository;
import tech.csm.repository.ProcResult;
import tech.csm.service.ContentPageService;

@Service
public class ContentPageServiceImpl implements ContentPageService {

	private final ContentPageRepository pageRepository;

	public ContentPageServiceImpl(ContentPageRepository pageRepository) {
		this.pageRepository = pageRepository;
	}

	@Override
	public List<ContentPageResponse> list() {
		return pageRepository.findAll(false, null).stream().map(p -> ContentPageResponse.from(p, false, false))
				.toList();
	}

	@Override
	public ContentPageResponse get(String slug, Integer version) {
		if (version != null && version < 1) {
			throw new ValidationException("version must be at least 1");
		}
		return ContentPageResponse.from(require(slug, version, false, null), false, false);
	}

	@Override
	public List<ContentPageResponse> versions(String slug) {
		List<ContentPageEntity> rows = pageRepository.findVersions(normalise(slug));
		if (rows.isEmpty()) {
			throw new ResourceNotFoundException("Page not found");
		}
		return rows.stream().map(p -> ContentPageResponse.from(p, false, false)).toList();
	}

	@Override
	public ContentPageResponse save(String slug, SavePageRequest request, AuthUser owner) {
		ProcResult result = pageRepository.save(normalise(slug), request.title().trim(), request.body().trim(),
				request.published() == null || request.published(), Boolean.TRUE.equals(request.notifyTenants()),
				owner.userId()).orThrow();
		return ContentPageResponse.from(require(slug, result.intOut("p_version"), false, null), false, false);
	}

	@Override
	public PageAcknowledgementsResponse acknowledgements(String slug) {
		ContentPageEntity page = require(slug, null, false, null);
		List<PageAckEntity> rows = pageRepository.findAcknowledgements(page.slug());
		List<PageAcknowledgementsResponse.Resident> tenants = rows.stream()
				.map(r -> new PageAcknowledgementsResponse.Resident(r.userId(), r.name(), r.phone(), r.units(),
						r.acknowledgedAt() != null, r.acknowledgedAt()))
				.toList();
		int done = (int) tenants.stream().filter(PageAcknowledgementsResponse.Resident::acknowledged).count();
		return new PageAcknowledgementsResponse(page.slug(), page.version(), tenants.size(), done,
				tenants.size() - done, tenants);
	}

	// ================================================================= tenant

	@Override
	public List<ContentPageResponse> myPages(int userId) {
		return pageRepository.findAll(true, userId).stream().map(p -> ContentPageResponse.from(p, true, false))
				.toList();
	}

	@Override
	public ContentPageResponse myPage(String slug, int userId) {
		return ContentPageResponse.from(require(slug, null, true, userId), true, false);
	}

	@Override
	public ContentPageResponse acknowledge(String slug, int userId) {
		pageRepository.acknowledge(normalise(slug), userId).orThrow();
		return myPage(slug, userId);
	}

	// ================================================================= public

	@Override
	public ContentPageResponse publicPage(String slug) {
		return ContentPageResponse.from(require(slug, null, true, null), false, true);
	}

	// ================================================================ helpers

	private ContentPageEntity require(String slug, Integer version, boolean onlyPublished, Integer userId) {
		return pageRepository.findBySlug(normalise(slug), version, onlyPublished, userId)
				.orElseThrow(() -> new ResourceNotFoundException("Page not found"));
	}

	private static String normalise(String slug) {
		return slug == null ? "" : slug.trim().toLowerCase(Locale.ROOT);
	}
}
