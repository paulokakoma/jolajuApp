package com.jolaju.backend.alert;

import java.math.BigDecimal;
import java.text.NumberFormat;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.EnumSet;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;

import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.event.EventRecorder;
import com.jolaju.backend.finance.FinanceService;
import com.jolaju.backend.finance.Payable;
import com.jolaju.backend.finance.PayableOccurrence;
import com.jolaju.backend.finance.PayableOccurrenceRepository;
import com.jolaju.backend.finance.PayableOccurrenceStatus;
import com.jolaju.backend.finance.PayableRepository;
import com.jolaju.backend.finance.dto.PayableOccurrenceResponse;
import com.jolaju.backend.security.AuthenticatedUser;
import com.jolaju.backend.sync.SyncChangeRecorder;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Alertas de contas a pagar (especificação financeira §4.5).
 *
 * O agendador corre no arranque e de hora a hora:
 * 1. gera as prestações em falta das contas recorrentes;
 * 2. passa as prestações a "A vencer" no dia de alerta e a "Vencida" depois do
 *    vencimento (publicando a mudança no change feed para as apps);
 * 3. cria um alerta por prestação — vencidas têm prioridade — e volta a
 *    destacar diariamente as vencidas já lidas até serem pagas;
 * 4. resolve os alertas de prestações pagas ou canceladas.
 * O alerta nunca cria saída financeira; "lido" não significa "pago".
 */
@Service
public class AlertService {

	private static final Logger log = LoggerFactory.getLogger(AlertService.class);
	private static final EnumSet<PayableOccurrenceStatus> OPEN = EnumSet.of(PayableOccurrenceStatus.PENDENTE,
			PayableOccurrenceStatus.A_VENCER, PayableOccurrenceStatus.VENCIDA);
	private static final EnumSet<Alert.Status> UNRESOLVED = EnumSet.of(Alert.Status.ATIVO, Alert.Status.LIDO,
			Alert.Status.SILENCIADO);
	private static final DateTimeFormatter DATE = DateTimeFormatter.ofPattern("dd/MM/yyyy");

	private final AlertRepository alertRepository;
	private final PayableOccurrenceRepository occurrenceRepository;
	private final PayableRepository payableRepository;
	private final FinanceService financeService;
	private final SyncChangeRecorder changeRecorder;
	private final EventRecorder eventRecorder;

	public AlertService(AlertRepository alertRepository, PayableOccurrenceRepository occurrenceRepository,
			PayableRepository payableRepository, FinanceService financeService, SyncChangeRecorder changeRecorder,
			EventRecorder eventRecorder) {
		this.alertRepository = alertRepository;
		this.occurrenceRepository = occurrenceRepository;
		this.payableRepository = payableRepository;
		this.financeService = financeService;
		this.changeRecorder = changeRecorder;
		this.eventRecorder = eventRecorder;
	}

	@EventListener(ApplicationReadyEvent.class)
	public void onStartup() {
		runSafely();
	}

	@Scheduled(cron = "${jolaju.alerts.cron:0 5 * * * *}")
	public void hourly() {
		runSafely();
	}

	/** Avaliação imediata (ex.: no fim de uma sincronização da gestão). */
	public Map<String, Integer> evaluateNow() {
		financeService.extendRecurringOccurrences();
		return evaluate(LocalDate.now(ZoneOffset.UTC));
	}

	private void runSafely() {
		try {
			int created = financeService.extendRecurringOccurrences();
			Map<String, Integer> result = evaluate(LocalDate.now(ZoneOffset.UTC));
			log.info("Alertas avaliados: {} prestações geradas, {}", created, result);
		}
		catch (RuntimeException exception) {
			log.error("Falha ao avaliar alertas de contas a pagar.", exception);
		}
	}

	/** Avalia estados e alertas para o dia indicado. Devolve contagens. */
	@Transactional
	public Map<String, Integer> evaluate(LocalDate today) {
		Instant now = Instant.now();
		Map<String, Integer> counts = new HashMap<>(Map.of("transitions", 0, "alerts", 0, "resolved", 0));
		Map<UUID, Payable> payables = new HashMap<>();

		for (PayableOccurrence occurrence : occurrenceRepository.findByStatusInOrderByDueDateAsc(List.copyOf(OPEN))) {
			PayableOccurrenceStatus next = occurrence.getDueDate().isBefore(today)
					? PayableOccurrenceStatus.VENCIDA
					: (!occurrence.getAlertDate().isAfter(today) ? PayableOccurrenceStatus.A_VENCER
							: PayableOccurrenceStatus.PENDENTE);
			if (next != occurrence.getStatus()) {
				occurrence.setStatus(next, now);
				occurrenceRepository.save(occurrence);
				changeRecorder.record("PAYABLE_OCCURRENCE", occurrence.getId(), "UPDATED",
						PayableOccurrenceResponse.from(occurrence), null, "scheduler");
				counts.merge("transitions", 1, Integer::sum);
			}
			if (next == PayableOccurrenceStatus.PENDENTE) {
				continue;
			}
			Payable payable = payables.computeIfAbsent(occurrence.getPayableId(),
					id -> payableRepository.findById(id).orElse(null));
			if (payable == null) {
				continue;
			}
			if (next == PayableOccurrenceStatus.VENCIDA) {
				resolveType(occurrence.getId(), Alert.Type.CONTA_A_VENCER, now);
			}
			if (upsert(occurrence, payable, next, today, now)) {
				counts.merge("alerts", 1, Integer::sum);
			}
		}

		for (Alert alert : alertRepository.findByStatusInOrderByPriorityDescCreatedAtDesc(UNRESOLVED)) {
			PayableOccurrence occurrence = occurrenceRepository.findById(alert.getOccurrenceId()).orElse(null);
			if (occurrence == null || !OPEN.contains(occurrence.getStatus())) {
				alert.resolve(now);
				publish(alert);
				counts.merge("resolved", 1, Integer::sum);
			}
		}
		return counts;
	}

	private boolean upsert(PayableOccurrence occurrence, Payable payable, PayableOccurrenceStatus status,
			LocalDate today, Instant now) {
		boolean overdue = status == PayableOccurrenceStatus.VENCIDA;
		Alert.Type type = overdue ? Alert.Type.CONTA_VENCIDA : Alert.Type.CONTA_A_VENCER;
		BigDecimal due = occurrence.getConfirmedAmount() != null && occurrence.getPaidAmount().signum() == 0
				? occurrence.getConfirmedAmount()
				: occurrence.getExpectedAmount();
		BigDecimal outstanding = due.subtract(occurrence.getPaidAmount()).max(BigDecimal.ZERO);
		long days = Math.abs(ChronoUnit.DAYS.between(today, occurrence.getDueDate()));
		String title = overdue
				? payable.getName() + " está vencida há " + days + (days == 1 ? " dia" : " dias")
				: payable.getName() + " vence a " + DATE.format(occurrence.getDueDate());
		String message = payable.getPayee() + " · " + money(outstanding) + " em falta";

		var existing = alertRepository.findByTypeAndOccurrenceId(type, occurrence.getId());
		if (existing.isPresent()) {
			Alert alert = existing.get();
			if (alert.getStatus() == Alert.Status.RESOLVIDO) {
				return false;
			}
			boolean changed = !alert.getTitle().equals(title) || !alert.getMessage().equals(message);
			// Vencida e por pagar: volta a destacar uma vez por dia depois de lida.
			if (overdue && alert.getStatus() == Alert.Status.LIDO && alert.getReadAt() != null
					&& alert.getReadAt().isBefore(now.minus(1, ChronoUnit.DAYS))) {
				alert.remind(now);
				changed = true;
			}
			if (changed) {
				alert.refresh(title, message, now);
				publish(alert);
			}
			return false;
		}
		Alert alert = alertRepository.save(new Alert(UUID.randomUUID(), type, occurrence.getId(),
				payable.getId(), title, message, overdue ? 2 : 1, now));
		eventRecorder.record("ALERT_CREATED", "ALERT", alert.getId(), null, "scheduler",
				Map.of("alertId", alert.getId(), "occurrenceId", occurrence.getId(), "type", type.name()));
		publish(alert);
		return true;
	}

	private void resolveType(UUID occurrenceId, Alert.Type type, Instant now) {
		alertRepository.findByTypeAndOccurrenceId(type, occurrenceId)
				.filter(a -> a.getStatus() != Alert.Status.RESOLVIDO)
				.ifPresent(a -> {
					a.resolve(now);
					publish(a);
				});
	}

	@Transactional
	public List<AlertView> list(boolean includeResolved) {
		// Pagamentos feitos desde a última avaliação resolvem já o alerta.
		Instant now = Instant.now();
		for (Alert alert : alertRepository.findByStatusInOrderByPriorityDescCreatedAtDesc(UNRESOLVED)) {
			PayableOccurrence occurrence = occurrenceRepository.findById(alert.getOccurrenceId()).orElse(null);
			if (occurrence == null || !OPEN.contains(occurrence.getStatus())) {
				alert.resolve(now);
				publish(alert);
			}
		}
		var statuses = includeResolved ? EnumSet.allOf(Alert.Status.class) : UNRESOLVED;
		return alertRepository.findByStatusInOrderByPriorityDescCreatedAtDesc(statuses).stream()
				.map(AlertView::from)
				.toList();
	}

	@Transactional
	public AlertView markRead(UUID id, AuthenticatedUser actor, String deviceId) {
		Alert alert = find(id);
		alert.markRead(Instant.now());
		eventRecorder.record("ALERT_READ", "ALERT", id, actor, deviceId, Map.of("alertId", id));
		publish(alert);
		return AlertView.from(alert);
	}

	@Transactional
	public AlertView silence(UUID id, String reason, AuthenticatedUser actor, String deviceId) {
		if (reason == null || reason.isBlank()) {
			throw ApiException.badRequest("REASON_REQUIRED", "Indique porque está a silenciar o alerta.");
		}
		Alert alert = find(id);
		alert.silence(reason.trim(), Instant.now());
		eventRecorder.record("ALERT_SILENCED", "ALERT", id, actor, deviceId,
				Map.of("alertId", id, "reason", reason.trim()));
		publish(alert);
		return AlertView.from(alert);
	}

	private void publish(Alert alert) {
		alertRepository.save(alert);
		changeRecorder.record("ALERT", alert.getId(), "UPDATED", AlertView.from(alert), null, "scheduler");
	}

	private Alert find(UUID id) {
		return alertRepository.findById(id)
				.orElseThrow(() -> ApiException.notFound("ALERT_NOT_FOUND", "Alerta não encontrado."));
	}

	private static String money(BigDecimal value) {
		NumberFormat format = NumberFormat.getNumberInstance(Locale.forLanguageTag("pt-PT"));
		format.setMinimumFractionDigits(2);
		format.setMaximumFractionDigits(2);
		return format.format(value) + " Kz";
	}
}
