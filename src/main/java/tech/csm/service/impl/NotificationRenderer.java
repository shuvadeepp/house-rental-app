package tech.csm.service.impl;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.List;
import java.util.Locale;
import java.util.Map;

import org.springframework.stereotype.Component;

import tech.csm.config.FrontendProperties;
import tech.csm.entity.NotificationEntity;
import tools.jackson.core.type.TypeReference;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * Turns a queued notification into the text people read. The template body holds numbered holes
 * ({{1}}, {{2}}...), the template lists the variable names in that order, and the notification
 * payload holds the values by name. Amounts get Indian digit grouping (1,25,000), and a missing
 * "link" falls back to a page of the web app that fits the template.
 */
@Component
public class NotificationRenderer {

	private static final JsonMapper MAPPER = JsonMapper.builder().build();
	private static final TypeReference<List<String>> NAMES = new TypeReference<>() {
	};

	/** Where the "link" of each template points when the payload does not carry one. */
	private static final Map<String, String> LINK_PATHS = Map.of("APPLICATION_APPROVED", "/tenant", "BILL_ISSUED",
			"/tenant/rent", "RENT_REMINDER", "/tenant/rent", "PAYMENT_RECEIVED", "/tenant/rent",
			"DAMAGE_DECISION", "/tenant/repairs", "MOVE_OUT_CHANGED", "/tenant", "AGREEMENT_UPDATED",
			"/tenant/agreement", "RULES_UPDATED", "/rules");

	private final FrontendProperties frontend;

	public NotificationRenderer(FrontendProperties frontend) {
		this.frontend = frontend;
	}

	public String render(NotificationEntity n) {
		JsonNode payload = parse(n.payload());
		if (n.templateBody() == null) {
			return n.payload() == null ? "" : n.payload();
		}
		List<String> names = names(n.templateVariables());
		String text = n.templateBody();
		for (int i = 0; i < names.size(); i++) {
			text = text.replace("{{" + (i + 1) + "}}", valueOf(names.get(i), payload, n.templateCode()));
		}
		return text.replaceAll("\\{\\{[0-9]+}}", "");
	}

	/** A short heading for the inbox, e.g. RENT_REMINDER becomes "Rent reminder". */
	public String title(String templateCode) {
		if (templateCode == null || templateCode.isBlank()) {
			return "Message";
		}
		String lower = templateCode.toLowerCase(Locale.ROOT).replace('_', ' ');
		return Character.toUpperCase(lower.charAt(0)) + lower.substring(1);
	}

	private String valueOf(String name, JsonNode payload, String templateCode) {
		JsonNode node = payload == null ? null : payload.get(name);
		if ("link".equals(name) && (node == null || node.isNull() || node.asString().isBlank())) {
			return frontend.baseUrl().replaceAll("/+$", "") + LINK_PATHS.getOrDefault(templateCode, "");
		}
		if (node == null || node.isNull()) {
			return "";
		}
		if (node.isNumber()) {
			return money(node.decimalValue());
		}
		String text = node.asString();
		// the stored procedures send amounts as text ("28000.00"); only variables named like an amount are formatted
		if (name.toLowerCase(Locale.ROOT).contains("amount") && text.matches("-?\\d+(\\.\\d+)?")) {
			return money(new BigDecimal(text));
		}
		return text;
	}

	/** 1250000 becomes 12,50,000; 450.5 becomes 450.50; whole amounts show no decimals. */
	static String money(BigDecimal value) {
		boolean whole = value.stripTrailingZeros().scale() <= 0;
		BigDecimal rounded = value.setScale(whole ? 0 : 2, RoundingMode.HALF_UP);
		String plain = rounded.abs().toPlainString();
		int dot = plain.indexOf('.');
		String integer = dot < 0 ? plain : plain.substring(0, dot);
		String fraction = dot < 0 ? "" : plain.substring(dot);
		StringBuilder grouped = new StringBuilder();
		int len = integer.length();
		if (len <= 3) {
			grouped.append(integer);
		} else {
			String head = integer.substring(0, len - 3);
			for (int i = 0; i < head.length(); i++) {
				if (i > 0 && (head.length() - i) % 2 == 0) {
					grouped.append(',');
				}
				grouped.append(head.charAt(i));
			}
			grouped.append(',').append(integer.substring(len - 3));
		}
		return (rounded.signum() < 0 ? "-" : "") + grouped + fraction;
	}

	private static JsonNode parse(String json) {
		if (json == null || json.isBlank()) {
			return null;
		}
		try {
			return MAPPER.readTree(json);
		} catch (RuntimeException ex) {
			return null;
		}
	}

	private static List<String> names(String json) {
		if (json == null || json.isBlank()) {
			return List.of();
		}
		try {
			return MAPPER.readValue(json, NAMES);
		} catch (RuntimeException ex) {
			return List.of();
		}
	}
}
