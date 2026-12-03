package tech.csm.entity;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalDateTime;

/** An m_unit row with its floor, status, photo summary and live tenant (owner/admin view). */
public record UnitEntity(Integer id, String code, String name, String description, Integer floorId,
		String floorName, Integer bedrooms, Integer bathrooms, Integer areaSqft, BigDecimal monthlyRent,
		BigDecimal maintenanceCharge, BigDecimal securityDeposit, Integer advanceMonths, String amenitiesJson, Integer statusId,
		String statusCode, String statusName, boolean listed, LocalDate listedFrom, boolean active,
		Integer photoCount, Integer coverPhotoId, Integer tenancyId, String tenantName, LocalDate agreementEnd,
		LocalDateTime createdAt, LocalDateTime updatedAt) {
}
