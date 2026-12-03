package tech.csm.entity;

import java.math.BigDecimal;
import java.time.LocalDate;

/** A publicly listed unit. Carries no deposit and no tenant data. */
public record PublicUnitEntity(Integer id, String code, String name, String description, Integer floorId,
		String floorName, Integer bedrooms, Integer bathrooms, Integer areaSqft, BigDecimal monthlyRent,
		BigDecimal maintenanceCharge, String amenitiesJson, Integer advanceMonths, BigDecimal advanceAmount,
		Integer photoCount, Integer coverPhotoId, LocalDate listedFrom) {
}
