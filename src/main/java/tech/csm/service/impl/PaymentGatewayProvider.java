package tech.csm.service.impl;

import java.util.List;
import java.util.Locale;

import org.springframework.stereotype.Component;

import tech.csm.entity.Setting;
import tech.csm.exception.BusinessRuleException;
import tech.csm.repository.SettingRepository;
import tech.csm.service.PaymentGateway;

/** Picks the gateway named by the PAYMENT_GATEWAY setting (changing it needs no restart). */
@Component
public class PaymentGatewayProvider {

	private final List<PaymentGateway> gateways;
	private final SettingRepository settingRepository;

	public PaymentGatewayProvider(List<PaymentGateway> gateways, SettingRepository settingRepository) {
		this.gateways = gateways;
		this.settingRepository = settingRepository;
	}

	/** The configured mode, upper case. Defaults to MOCK when the setting is missing. */
	public String mode() {
		return settingRepository.findByKey("PAYMENT_GATEWAY").map(Setting::value)
				.map(v -> v.trim().toUpperCase(Locale.ROOT)).filter(v -> !v.isEmpty()).orElse("MOCK");
	}

	/** The active gateway, or a clear error when the configured one is not built yet. */
	public PaymentGateway current() {
		String mode = mode();
		return gateways.stream().filter(g -> g.code().equals(mode)).findFirst()
				.orElseThrow(() -> new BusinessRuleException("Online payment through " + mode
						+ " is not available yet. Set PAYMENT_GATEWAY to MOCK for the demo, "
						+ "or ask the owner to record your payment"));
	}
}
