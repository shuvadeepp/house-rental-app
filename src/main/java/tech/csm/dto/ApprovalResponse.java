package tech.csm.dto;

/**
 * Result of approving an application: the application, the tenancy that was created, the tenant's
 * user id (the tenant signs in with a phone OTP) and how many other applications were auto-rejected.
 */
public record ApprovalResponse(ApplicationResponse application, Integer tenancyId, Integer tenantUserId,
		Integer rejectedOtherApplications, String message) {
}
