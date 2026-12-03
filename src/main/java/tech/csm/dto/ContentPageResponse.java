package tech.csm.dto;

import java.time.LocalDateTime;

import com.fasterxml.jackson.annotation.JsonInclude;

import tech.csm.entity.ContentPageEntity;

/**
 * An editable page (for example the house rules). {@code body} is only in the detail. {@code acknowledged} is
 * filled only in the tenant's own view (true once they acknowledged THIS version); {@code ackCount} is for the owner.
 */
public record ContentPageResponse(String slug, String title, Integer version, boolean current, boolean published,
		@JsonInclude(JsonInclude.Include.NON_NULL) String body, Integer bodyLength, String updatedBy,
		LocalDateTime updatedAt, @JsonInclude(JsonInclude.Include.NON_NULL) Boolean acknowledged,
		LocalDateTime acknowledgedAt, @JsonInclude(JsonInclude.Include.NON_NULL) Integer ackCount) {

	/** forTenant: tenants see whether they acknowledged; the owner sees how many did. */
	public static ContentPageResponse from(ContentPageEntity p, boolean forTenant, boolean forPublic) {
		return new ContentPageResponse(p.slug(), p.title(), p.version(), p.current(), p.published(), p.body(),
				p.bodyLength(), forPublic ? null : p.updatedByName(),
				p.updatedAt() != null ? p.updatedAt() : p.createdAt(), forTenant ? p.acknowledgedAt() != null : null,
				forTenant ? p.acknowledgedAt() : null, forTenant || forPublic ? null : p.ackCount());
	}
}
