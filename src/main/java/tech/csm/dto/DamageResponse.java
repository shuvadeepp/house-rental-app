package tech.csm.dto;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;

import tech.csm.entity.DamageEntity;
import tech.csm.entity.DamageLogEntity;
import tech.csm.entity.DamagePhotoEntity;

/**
 * A damage request. {@code severity} is null until the owner decides. {@code cost} holds the owner's decision
 * (estimated repair cost and who pays how much). {@code bill} is the SEPARATE damage bill for the tenant's share;
 * {@code bill.pending} means the decision needs a bill that has not been created yet (the owner can retry).
 * {@code photos} and {@code history} are filled in the detail only (null in lists).
 */
public record DamageResponse(Integer id, String requestNo, Integer tenancyId, Unit unit, Tenant tenant,
		Category category, String title, String description, String severity, String severityName, String status,
		String statusName, Cost cost, String ownerNote, String decidedBy, LocalDateTime decidedAt,
		LocalDateTime resolvedAt, Bill bill, Integer photoCount, LocalDateTime createdAt, LocalDateTime updatedAt,
		List<Photo> photos, List<Step> history) {

	public record Unit(Integer id, String code, String name) {
	}

	public record Tenant(Integer id, String name, String phone) {
	}

	public record Category(Integer id, String code, String name) {
	}

	/** {@code bearer} is OWNER, TENANT or SPLIT. All amounts are null until the owner decides. */
	public record Cost(String bearer, String bearerName, BigDecimal estimated, BigDecimal tenantShare,
			BigDecimal tenantSharePercent, BigDecimal ownerShare) {
	}

	/** All null while nothing is billed. {@code pending} is true when a bill is due but not created yet. */
	public record Bill(Integer id, String billNo, String status, BigDecimal outstanding, boolean pending) {
	}

	/** {@code stage}: REPORT (before), INSPECTION (owner's check) or RESOLUTION (after the repair). */
	public record Photo(Integer id, String stage, String url, String uploadedBy, LocalDateTime createdAt) {
	}

	public record Step(String from, String to, String comment, String changedBy, LocalDateTime at) {
	}

	public static String photoUrl(Integer photoId) {
		return photoId == null ? null : "/api/damage-photos/" + photoId + "/file";
	}

	public static DamageResponse from(DamageEntity d, List<DamagePhotoEntity> photos, List<DamageLogEntity> log) {
		return new DamageResponse(d.id(), d.requestNo(), d.tenancyId(), new Unit(d.unitId(), d.unitCode(), d.unitName()),
				new Tenant(d.userId(), d.tenantName(), d.tenantPhone()),
				new Category(d.categoryId(), d.categoryCode(), d.categoryName()), d.title(), d.description(),
				d.severityCode(), d.severityName(), d.statusCode(), d.statusName(),
				new Cost(d.bearerCode(), d.bearerName(), d.estimatedAmount(), d.tenantShareAmount(),
						d.tenantSharePercent(), d.ownerShareAmount()),
				d.ownerNote(), d.decidedByName(), d.decidedAt(), d.resolvedAt(),
				new Bill(d.billId(), d.billNo(), d.billStatusCode(), d.billOutstanding(), d.billPending()),
				d.photoCount(), d.createdAt(), d.updatedAt(),
				photos == null ? null
						: photos.stream().map(p -> new Photo(p.id(), p.stage(), photoUrl(p.id()), p.uploadedByName(),
								p.createdAt())).toList(),
				log == null ? null
						: log.stream().map(l -> new Step(l.fromCode(), l.toCode(), l.comment(), l.changedByName(),
								l.createdAt())).toList());
	}
}
