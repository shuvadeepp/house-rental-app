package tech.csm.entity;

/** A person who will live in the unit with the applicant. */
public record ApplicationOccupantEntity(Integer id, Integer applicationId, String name, String relation,
		Integer age) {
}
