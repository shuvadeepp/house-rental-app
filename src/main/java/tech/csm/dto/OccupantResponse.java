package tech.csm.dto;

import tech.csm.entity.ApplicationOccupantEntity;

public record OccupantResponse(Integer id, String name, String relation, Integer age) {

	public static OccupantResponse from(ApplicationOccupantEntity o) {
		return new OccupantResponse(o.id(), o.name(), o.relation(), o.age());
	}
}
