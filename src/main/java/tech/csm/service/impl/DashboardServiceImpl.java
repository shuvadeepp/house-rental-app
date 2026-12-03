package tech.csm.service.impl;

import java.time.YearMonth;

import org.springframework.stereotype.Service;

import tech.csm.dto.DashboardResponse;
import tech.csm.dto.TenantDashboardResponse;
import tech.csm.entity.DashboardRows.Summary;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.repository.DashboardRepository;
import tech.csm.service.DashboardService;

@Service
public class DashboardServiceImpl implements DashboardService {

	private static final int LIST_SIZE = 5;
	private static final int MOVE_OUT_DAYS = 60;
	private static final int TREND_MONTHS = 6;

	private final DashboardRepository repository;

	public DashboardServiceImpl(DashboardRepository repository) {
		this.repository = repository;
	}

	@Override
	public DashboardResponse owner(YearMonth month) {
		Summary s = repository.summary(month == null ? null : month.atDay(1));
		return new DashboardResponse(s.month(),
				new DashboardResponse.Units(s.unitsTotal(), s.unitsOccupied(), s.unitsAvailable(),
						s.unitsNotForRent(), s.unitsListed()),
				new DashboardResponse.Tenancies(s.tenanciesLive(), s.noticesGiven(), s.moveOutsNext30Days(),
						s.activeTenants(), s.monthlyRentRoll()),
				new DashboardResponse.Rent(s.billsThisMonth(), s.billedThisMonth(), s.rentDueThisMonth(),
						s.collectedThisMonth(), s.fromAdvanceThisMonth(), s.overdueAmount(), s.overdueBills(),
						s.paidBillsThisMonth(), s.unpaidBillsThisMonth()),
				new DashboardResponse.Applications(s.applicationsPending(), s.applicationsVisitScheduled(),
						s.applicationsReadyToDecide(), s.refundsDue()),
				new DashboardResponse.Damage(s.damageOpen(), s.damageAwaitingDecision()),
				new DashboardResponse.Messages(s.notificationsQueued(), s.notificationsFailed()),
				repository.overdueBills(LIST_SIZE), repository.recentApplications(LIST_SIZE),
				repository.upcomingMoveOuts(MOVE_OUT_DAYS, LIST_SIZE), repository.monthlyTrend(TREND_MONTHS));
	}

	@Override
	public TenantDashboardResponse tenant(int userId) {
		return repository.tenant(userId).map(TenantDashboardResponse::from)
				.orElseThrow(() -> new ResourceNotFoundException("User not found"));
	}
}
