package tech.csm.dto;

/** What one dispatcher run did with the queue. */
public record DispatchResponse(int claimed, int sent, int failed) {
}
