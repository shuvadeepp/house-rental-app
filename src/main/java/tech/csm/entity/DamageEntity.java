package tech.csm.entity;

import java.math.BigDecimal;
import java.time.LocalDateTime;

/** One row of USP_DAMAGE_GET_ALL / USP_DAMAGE_GET_BY_ID (both return the same columns). */
public record DamageEntity(Integer id, String requestNo, Integer tenancyId, Integer unitId, String unitCode,
		String unitName, Integer userId, String tenantName, String tenantPhone, Integer categoryId,
		String categoryCode, String categoryName, String title, String description, Integer severityId,
		String severityCode, String severityName, Integer bearerId, String bearerCode, String bearerName,
		BigDecimal estimatedAmount, BigDecimal tenantShareAmount, BigDecimal tenantSharePercent,
		BigDecimal ownerShareAmount, String ownerNote, Integer statusId, String statusCode, String statusName,
		Integer decidedBy, String decidedByName, LocalDateTime decidedAt, LocalDateTime resolvedAt, Integer billId,
		String billNo, String billStatusCode, BigDecimal billOutstanding, Integer photoCount, boolean billPending,
		LocalDateTime createdAt, LocalDateTime updatedAt) {
}
