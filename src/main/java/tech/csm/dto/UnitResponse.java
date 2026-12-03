package tech.csm.dto;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;

import tech.csm.entity.UnitEntity;
import tech.csm.util.AmenitiesJson;

/** A unit as the owner/admin screens see it. */
public record UnitResponse(Integer id, String code, String name, String description, Integer floorId, String floor,
		Integer bedrooms, Integer bathrooms, Integer areaSqft, BigDecimal monthlyRent, BigDecimal maintenance,
		BigDecimal securityDeposit, Integer advanceMonths, BigDecimal advanceAmount, List<String> amenities, Integer statusId, String status, String statusName,
		boolean listed, LocalDate listedFrom, boolean active, Integer photoCount, String coverPhotoUrl,
		Integer tenancyId, String tenantName, LocalDate agreementEnds, LocalDateTime createdAt,
		LocalDateTime updatedAt) {

	private static BigDecimal advanceAmount(UnitEntity u) {
		if (u.monthlyRent() == null || u.advanceMonths() == null) {
			return null;
		}
		return u.monthlyRent().multiply(BigDecimal.valueOf(u.advanceMonths()));
	}

	public static UnitResponse from(UnitEntity u) {
		return new UnitResponse(u.id(), u.code(), u.name(), u.description(), u.floorId(), u.floorName(),
				u.bedrooms(), u.bathrooms(), u.areaSqft(), u.monthlyRent(), u.maintenanceCharge(),
				u.securityDeposit(), u.advanceMonths(), advanceAmount(u), AmenitiesJson.fromJson(u.amenitiesJson()), u.statusId(), u.statusCode(),
				u.statusName(), u.listed(), u.listedFrom(), u.active(), u.photoCount(),
				UnitPhotoResponse.urlFor(u.coverPhotoId()), u.tenancyId(), u.tenantName(), u.agreementEnd(),
				u.createdAt(), u.updatedAt());
	}
}
