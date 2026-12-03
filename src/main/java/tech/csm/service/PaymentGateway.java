package tech.csm.service;

import java.math.BigDecimal;

/**
 * One online payment provider. Today only the DEMO gateway exists. A real provider (Razorpay) is added
 * later as another implementation of this interface, selected by the PAYMENT_GATEWAY setting; the
 * stored procedures that record the result do not change.
 */
public interface PaymentGateway {

	/** Value of the PAYMENT_GATEWAY setting that selects this gateway, e.g. MOCK or RAZORPAY. */
	String code();

	/** True when no real money moves (the checkout is a demo). */
	boolean isDemo();

	/** Creates an order at the gateway and returns the gateway's order id. */
	String createOrder(BigDecimal amount, String receipt);
}
