package tech.csm.dto;

/** Returned by create endpoints that only need to hand back the new id. */
public record IdResponse(Integer id) {
}
