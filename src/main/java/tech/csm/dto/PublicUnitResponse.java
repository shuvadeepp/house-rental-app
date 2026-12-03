package tech.csm.dto;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.List;

import com.fasterxml.jackson.annotation.JsonInclude;

import tech.csm.entity.PublicUnitEntity;
import tech.csm.util.AmenitiesJson;

/**
 * A unit on the public listing. {@code photos} is filled only on the detail endpoint.
 * {@code advanceAmount} = ADVANCE_MONTHS x monthlyRent.
 */
public record PublicUnitResponse(Integer id, String code, String name, String description, Integer floorId,
		String floor, Integer bedrooms, Integer bathrooms, Integer areaSqft, BigDecimal monthlyRent,
		BigDecimal maintenance, List<String> amenities, Integer advanceMonths, BigDecimal advanceAmount,
		Integer photoCount, String coverPhotoUrl, LocalDate listedFrom,
		@JsonInclude(JsonInclude.Include.NON_NULL) List<UnitPhotoResponse> photos) {

	public static PublicUnitResponse from(PublicUnitEntity u, List<UnitPhotoResponse> photos) {
		return new PublicUnitResponse(u.id(), u.code(), u.name(), u.description(), u.floorId(), u.floorName(),
				u.bedrooms(), u.bathrooms(), u.areaSqft(), u.monthlyRent(), u.maintenanceCharge(),
				AmenitiesJson.fromJson(u.amenitiesJson()), u.advanceMonths(), u.advanceAmount(), u.photoCount(),
				UnitPhotoResponse.urlFor(u.coverPhotoId()), u.listedFrom(), photos);
	}
}
