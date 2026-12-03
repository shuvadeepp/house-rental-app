package tech.csm.dto;

import java.time.LocalDateTime;
import java.util.List;

/** Which resident tenants have (and have not) acknowledged the CURRENT version of a page. Pending ones come first. */
public record PageAcknowledgementsResponse(String slug, Integer version, int residents, int acknowledged, int pending,
		List<Resident> tenants) {

	public record Resident(Integer userId, String name, String phone, String units, boolean acknowledged,
			LocalDateTime acknowledgedAt) {
	}
}
