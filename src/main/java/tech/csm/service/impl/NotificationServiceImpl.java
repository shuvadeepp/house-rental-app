package tech.csm.service.impl;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

import tech.csm.config.NotificationProperties;
import tech.csm.dto.AuthUser;
import tech.csm.dto.DispatchResponse;
import tech.csm.dto.InboxResponse;
import tech.csm.dto.NotificationResponse;
import tech.csm.dto.NotificationSummaryResponse;
import tech.csm.dto.PageResponse;
import tech.csm.entity.NotificationEntity;
import tech.csm.exception.ResourceNotFoundException;
import tech.csm.exception.ValidationException;
import tech.csm.repository.NotificationRepository;
import tech.csm.repository.PagedRows;
import tech.csm.repository.ProcResult;
import tech.csm.service.ChannelSender;
import tech.csm.service.NotificationService;

@Service
public class NotificationServiceImpl implements NotificationService {

	private static final Logger log = LoggerFactory.getLogger(NotificationServiceImpl.class);

	private final NotificationRepository repository;
	private final NotificationRenderer renderer;
	private final NotificationProperties properties;
	private final Map<String, ChannelSender> senders;

	public NotificationServiceImpl(NotificationRepository repository, NotificationRenderer renderer,
			NotificationProperties properties, List<ChannelSender> senders) {
		this.repository = repository;
		this.renderer = renderer;
		this.properties = properties;
		this.senders = senders.stream().collect(Collectors.toMap(ChannelSender::channel, Function.identity()));
	}

	// ============================================================ owner / admin

	@Override
	public PageResponse<NotificationResponse> list(int page, int size, String search, Integer statusId,
			Integer channelId, String templateCode, Integer userId, String refType, LocalDate from, LocalDate to) {
		if (from != null && to != null && from.isAfter(to)) {
			throw new ValidationException("'from' date cannot be after 'to' date");
		}
		PagedRows<NotificationEntity> rows = repository.findAll(page, size, blankToNull(search), statusId, channelId,
				blankToNull(templateCode), userId, blankToNull(refType), from, to);
		return PageResponse.of(rows.rows().stream().map(this::toResponse).toList(), page, size, rows.totalRows());
	}

	@Override
	public NotificationResponse get(long id) {
		return repository.findById(id).map(this::toResponse)
				.orElseThrow(() -> new ResourceNotFoundException("Notification not found"));
	}

	@Override
	public NotificationSummaryResponse summary() {
		return NotificationSummaryResponse.from(repository.summary());
	}

	@Override
	public NotificationResponse retry(long id, AuthUser actor) {
		repository.retry(id, actor.userId()).orThrow();
		return get(id);
	}

	@Override
	public int retryFailed(AuthUser actor) {
		return repository.retryFailed(actor.userId()).orThrow().intOut("p_count");
	}

	// ============================================================ dispatcher

	@Override
	public DispatchResponse dispatch() {
		ProcResult claim = repository.claim(properties.batchSize()).orThrow();
		List<NotificationEntity> batch = claim.rows();
		int sent = 0;
		int failed = 0;
		for (NotificationEntity n : batch) {
			if (deliver(n)) {
				sent++;
			} else {
				failed++;
			}
		}
		if (!batch.isEmpty()) {
			log.info("Notification dispatch: {} taken from the queue, {} sent, {} failed", batch.size(), sent, failed);
		}
		return new DispatchResponse(batch.size(), sent, failed);
	}

	/** Sends one claimed message and records the outcome. Returns true when it was sent. */
	private boolean deliver(NotificationEntity n) {
		try {
			if (!n.optIn()) {
				return fail(n, "The recipient has turned messages off");
			}
			ChannelSender sender = senders.get(n.channelCode());
			if (sender == null) {
				return fail(n, "No sender is set up for the channel " + n.channelCode());
			}
			if (sender.needsPhone() && (n.phone() == null || n.phone().isBlank())) {
				return fail(n, "The recipient has no phone number");
			}
			String providerId = sender.send(n.phone(), renderer.render(n), n.templateCode());
			repository.markSent(n.id(), providerId).orThrow();
			return true;
		} catch (RuntimeException ex) {
			return fail(n, ex.getMessage() == null ? ex.getClass().getSimpleName() : ex.getMessage());
		}
	}

	private boolean fail(NotificationEntity n, String reason) {
		try {
			repository.markFailed(n.id(), reason).orThrow();
		} catch (RuntimeException ex) {
			log.error("Could not record the failure of notification {}: {}", n.id(), ex.getMessage());
		}
		return false;
	}

	// ================================================================ inbox

	@Override
	public InboxResponse inbox(int userId, int page, int size, boolean unreadOnly) {
		ProcResult result = repository.findMine(userId, page, size, unreadOnly);
		List<NotificationEntity> rows = result.rows();
		List<InboxResponse.Message> items = rows.stream()
				.map(n -> new InboxResponse.Message(n.id(), renderer.title(n.templateCode()), renderer.render(n),
						"READ".equals(n.statusCode()), n.refType(), n.refId(), n.createdAt()))
				.toList();
		long total = result.totalRows();
		int pages = size <= 0 ? 0 : (int) Math.ceil((double) total / size);
		Integer unread = result.intOut("p_unread");
		return new InboxResponse(items, page, size, total, pages, unread == null ? 0 : unread);
	}

	@Override
	public int unreadCount(int userId) {
		Integer unread = repository.findMine(userId, 1, 1, true).intOut("p_unread");
		return unread == null ? 0 : unread;
	}

	@Override
	public void markRead(long id, int userId) {
		repository.markRead(id, userId).orThrow();
	}

	@Override
	public int markAllRead(int userId) {
		return repository.markAllRead(userId).orThrow().intOut("p_count");
	}

	// ============================================================ helpers

	private NotificationResponse toResponse(NotificationEntity n) {
		return new NotificationResponse(n.id(), n.templateCode(), renderer.title(n.templateCode()), n.channelCode(),
				n.userId(), n.userName(), n.phone(), renderer.render(n), n.statusCode(), n.statusName(),
				n.providerMessageId() != null && n.providerMessageId().startsWith("CLAIM-") ? null
						: n.providerMessageId(),
				n.error(), n.refType(), n.refId(), n.createdAt(), n.sentAt());
	}

	private static String blankToNull(String value) {
		return value == null || value.isBlank() ? null : value.trim();
	}
}
