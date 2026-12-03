package tech.csm.service;

import java.time.YearMonth;

import tech.csm.dto.DashboardResponse;
import tech.csm.dto.TenantDashboardResponse;

public interface DashboardService {

	/** The owner dashboard for a month (default: this month): cards, overdue bills, applications, move-outs, trend. */
	DashboardResponse owner(YearMonth month);

	/** A tenant's own overview. */
	TenantDashboardResponse tenant(int userId);
}
