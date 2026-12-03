package tech.csm.service.impl;

import java.math.BigDecimal;
import java.util.UUID;

import org.springframework.stereotype.Component;

import tech.csm.service.PaymentGateway;

/** DEMO gateway: no money moves. An "order" is just a random id; the demo checkout confirms it. */
@Component
public class MockPaymentGateway implements PaymentGateway {

	@Override
	public String code() {
		return "MOCK";
	}

	@Override
	public boolean isDemo() {
		return true;
	}

	@Override
	public String createOrder(BigDecimal amount, String receipt) {
		return "MOCK-ORD-" + UUID.randomUUID();
	}
}
