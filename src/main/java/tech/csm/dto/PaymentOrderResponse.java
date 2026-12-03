package tech.csm.dto;

import java.math.BigDecimal;

/**
 * A payment the tenant has started. {@code gateway} is MOCK for now (a DEMO checkout): finish it with
 * POST /api/my/payments/{paymentId}/mock-confirm. With a real gateway the checkout screen of the gateway
 * would take {@code orderId} instead.
 */
public record PaymentOrderResponse(Integer paymentId, String orderId, String gateway, boolean demo,
		BigDecimal amount, String billNo, String nextStep) {
}
