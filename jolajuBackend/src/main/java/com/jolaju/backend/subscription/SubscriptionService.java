package com.jolaju.backend.subscription;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.ZoneId;
import java.util.Comparator;
import java.util.List;
import java.util.UUID;

import com.jolaju.backend.client.Client;
import com.jolaju.backend.client.ClientRepository;
import com.jolaju.backend.common.api.ApiException;
import com.jolaju.backend.delivery.Delivery;
import com.jolaju.backend.delivery.DeliveryRepository;
import com.jolaju.backend.delivery.DeliveryService;
import com.jolaju.backend.delivery.DeliveryStatus;
import com.jolaju.backend.delivery.dto.DeliveryRequest;
import com.jolaju.backend.delivery.dto.DeliveryResponse;
import com.jolaju.backend.order.OrderRepository;
import com.jolaju.backend.order.OrderService;
import com.jolaju.backend.order.OrderSource;
import com.jolaju.backend.order.dto.OrderItemRequest;
import com.jolaju.backend.order.dto.OrderRequest;
import com.jolaju.backend.order.dto.OrderResponse;
import com.jolaju.backend.security.AuthenticatedUser;
import com.jolaju.backend.sync.SyncChangeRecorder;
import com.jolaju.backend.subscription.SubscriptionDtos.EndRequest;
import com.jolaju.backend.subscription.SubscriptionDtos.ExtraRequest;
import com.jolaju.backend.subscription.SubscriptionDtos.PlanRequest;
import com.jolaju.backend.subscription.SubscriptionDtos.PlanResponse;
import com.jolaju.backend.subscription.SubscriptionDtos.PromotionRequest;
import com.jolaju.backend.subscription.SubscriptionDtos.PromotionResponse;
import com.jolaju.backend.subscription.SubscriptionDtos.SubscribeRequest;
import com.jolaju.backend.subscription.SubscriptionDtos.SubscriptionResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.context.event.EventListener;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.util.StringUtils;

/**
 * Planos, promoções e subscrições. Uma subscrição gera as entregas do ciclo
 * (N abastecimentos de X em X dias, sem entregador: a gestão atribui) e
 * renova-se sozinha até ser terminada.
 */
@Service
public class SubscriptionService {

	private static final Logger log = LoggerFactory.getLogger(SubscriptionService.class);
	static final ZoneId LUANDA = ZoneId.of("Africa/Luanda");
	/** Hora indicativa das entregas geradas (as entregas expiram às 23:59). */
	private static final LocalTime DELIVERY_TIME = LocalTime.of(9, 0);
	private static final String ITEM = "Garrafão de água 20 L";

	private final PlanRepository plans;
	private final PromotionRepository promotions;
	private final SubscriptionRepository subscriptions;
	private final SubscriptionDeliveryRepository links;
	private final ClientRepository clients;
	private final DeliveryRepository deliveries;
	private final OrderService orderService;
	private final DeliveryService deliveryService;
	private final TransactionTemplate tx;
	private final OrderRepository orders;
	private final SyncChangeRecorder changes;

	public SubscriptionService(PlanRepository plans, PromotionRepository promotions,
			SubscriptionRepository subscriptions, SubscriptionDeliveryRepository links, ClientRepository clients,
			DeliveryRepository deliveries, OrderService orderService, DeliveryService deliveryService,
			TransactionTemplate tx, OrderRepository orders, SyncChangeRecorder changes) {
		this.orders = orders;
		this.changes = changes;
		this.plans = plans;
		this.promotions = promotions;
		this.subscriptions = subscriptions;
		this.links = links;
		this.clients = clients;
		this.deliveries = deliveries;
		this.orderService = orderService;
		this.deliveryService = deliveryService;
		this.tx = tx;
	}

	// ------------------------------------------------------------------ Planos

	@Transactional(readOnly = true)
	public List<PlanResponse> listPlans() {
		return plans.findAll().stream()
				.sorted(Comparator.comparing(Plan::getName, String.CASE_INSENSITIVE_ORDER))
				.map(PlanResponse::from).toList();
	}

	@Transactional
	public PlanResponse savePlan(UUID id, PlanRequest r) {
		Instant now = Instant.now();
		Plan plan = id == null ? new Plan(UUID.randomUUID(), now)
				: plans.findById(id).orElseThrow(() -> ApiException.notFound("PLAN_NOT_FOUND", "Plano não encontrado."));
		return applyPlan(plan, r, now);
	}

	/** Criado ou alterado offline: o id vem do telemóvel. */
	@Transactional
	public PlanResponse upsertPlan(UUID id, PlanRequest r) {
		Instant now = Instant.now();
		return applyPlan(plans.findById(id).orElseGet(() -> new Plan(id, now)), r, now);
	}

	private PlanResponse applyPlan(Plan plan, PlanRequest r, Instant now) {
		plan.update(r.name().trim(), r.refillsPerCycle(), r.intervalDays(),
				r.bottlesPerRefill() == null ? 1 : r.bottlesPerRefill(), r.price(),
				r.active() == null || r.active(), now);
		return PlanResponse.from(plans.save(plan));
	}

	// -------------------------------------------------------------- Promoções

	@Transactional(readOnly = true)
	public List<PromotionResponse> listPromotions() {
		return promotions.findAll().stream()
				.sorted(Comparator.comparing(Promotion::getName, String.CASE_INSENSITIVE_ORDER))
				.map(PromotionResponse::from).toList();
	}

	@Transactional
	public PromotionResponse savePromotion(UUID id, PromotionRequest r) {
		if (r.startsOn() != null && r.endsOn() != null && r.endsOn().isBefore(r.startsOn())) {
			throw ApiException.badRequest("INVALID_DATES", "A data de fim é anterior à de início.");
		}
		Instant now = Instant.now();
		Promotion promotion = id == null ? new Promotion(UUID.randomUUID(), now)
				: promotions.findById(id)
						.orElseThrow(() -> ApiException.notFound("PROMOTION_NOT_FOUND", "Promoção não encontrada."));
		return applyPromotion(promotion, r, now);
	}

	/** Criada ou alterada offline: o id vem do telemóvel. */
	@Transactional
	public PromotionResponse upsertPromotion(UUID id, PromotionRequest r) {
		if (r.startsOn() != null && r.endsOn() != null && r.endsOn().isBefore(r.startsOn())) {
			throw ApiException.badRequest("INVALID_DATES", "A data de fim é anterior à de início.");
		}
		Instant now = Instant.now();
		return applyPromotion(promotions.findById(id).orElseGet(() -> new Promotion(id, now)), r, now);
	}

	private PromotionResponse applyPromotion(Promotion promotion, PromotionRequest r, Instant now) {
		promotion.update(r.name().trim(), r.discountPercent() == null ? BigDecimal.ZERO : r.discountPercent(),
				r.freeRefills() == null ? 0 : r.freeRefills(), r.startsOn(), r.endsOn(),
				r.active() == null || r.active(), now);
		return PromotionResponse.from(promotions.save(promotion));
	}

	// ------------------------------------------------------------ Subscrições

	/** Subscrições de um cliente, ou de todos sem [clientId]. */
	@Transactional(readOnly = true)
	public List<SubscriptionResponse> listByClient(UUID clientId) {
		List<Subscription> list = clientId == null ? subscriptions.findAll()
				: subscriptions.findByClientIdOrderByCreatedAtDesc(clientId);
		return list.stream().map(this::toResponse).toList();
	}

	@Transactional
	public SubscriptionResponse subscribe(SubscribeRequest r, AuthenticatedUser actor, String deviceId) {
		return subscribe(UUID.randomUUID(), r, actor, deviceId);
	}

	/** Com o id gerado no telemóvel (subscrição feita offline). */
	@Transactional
	public SubscriptionResponse subscribe(UUID id, SubscribeRequest r, AuthenticatedUser actor, String deviceId) {
		Subscription existing = subscriptions.findById(id).orElse(null);
		if (existing != null) return toResponse(existing);
		clients.findById(r.clientId())
				.orElseThrow(() -> ApiException.notFound("CLIENT_NOT_FOUND", "Cliente não encontrado."));
		if (subscriptions.findFirstByClientIdAndStatus(r.clientId(), SubscriptionStatus.ATIVA).isPresent()) {
			throw ApiException.conflict("SUBSCRIPTION_ACTIVE", "O cliente já tem uma subscrição ativa.");
		}
		Plan plan = plans.findById(r.planId())
				.filter(Plan::isActive)
				.orElseThrow(() -> ApiException.notFound("PLAN_NOT_FOUND", "Plano não encontrado ou inativo."));
		LocalDate start = r.startsOn() == null ? LocalDate.now(LUANDA) : r.startsOn();
		Promotion promotion = null;
		if (r.promotionId() != null) {
			promotion = promotions.findById(r.promotionId())
					.orElseThrow(() -> ApiException.notFound("PROMOTION_NOT_FOUND", "Promoção não encontrada."));
			if (!promotion.isValidOn(start)) {
				throw ApiException.badRequest("PROMOTION_INVALID", "A promoção não é válida nesta data.");
			}
		}
		BigDecimal discount = promotion == null ? BigDecimal.ZERO : promotion.getDiscountPercent();
		BigDecimal price = plan.getPrice()
				.multiply(BigDecimal.valueOf(100).subtract(discount))
				.divide(BigDecimal.valueOf(100), 2, RoundingMode.HALF_UP);
		Subscription sub = new Subscription(id, r.clientId(), plan, promotion, start, price,
				Instant.now());
		subscriptions.save(sub);
		generateCycle(sub, start, actor, deviceId);
		return toResponse(sub);
	}

	/** Termina a subscrição: apaga as entregas ainda por fazer (não ficam canceladas a ocupar as listas). */
	@Transactional
	public SubscriptionResponse end(UUID id, EndRequest r, AuthenticatedUser actor, String deviceId) {
		Subscription sub = find(id);
		if (sub.getStatus() != SubscriptionStatus.ATIVA) {
			throw ApiException.badRequest("SUBSCRIPTION_ENDED", "A subscrição já está terminada.");
		}
		for (SubscriptionDelivery link : links.findBySubscriptionIdOrderByScheduledOnAsc(id)) {
			deliveries.findById(link.getDeliveryId())
					.filter(SubscriptionService::isOpen)
					.ifPresent(d -> removeLinked(link, actor));
		}
		sub.end(r.reason().trim(), Instant.now());
		return toResponse(subscriptions.save(sub));
	}

	/** Entrega extra pedida pelo cliente, no dia escolhido pela gestão. */
	@Transactional
	public SubscriptionResponse extra(UUID id, ExtraRequest r, AuthenticatedUser actor, String deviceId) {
		Subscription sub = find(id);
		if (sub.getStatus() != SubscriptionStatus.ATIVA) {
			throw ApiException.badRequest("SUBSCRIPTION_ENDED", "A subscrição está terminada.");
		}
		int bottles = r.bottles() == null ? sub.getBottlesPerRefill() : r.bottles();
		createDelivery(sub, r.date(), SubscriptionDelivery.EXTRA, bottles, "Entrega extra", actor, deviceId);
		return toResponse(sub);
	}

	// --------------------------------------------------------------- Renovação

	@EventListener(ApplicationReadyEvent.class)
	public void onStartup() {
		renewDue();
		try {
			tx.executeWithoutResult(status -> removeCancelledOfEnded());
			tx.executeWithoutResult(status -> removeOpenWork(orders.findOpenOfDeletedClients(), null));
		}
		catch (RuntimeException exception) {
			log.error("Falha a limpar entregas canceladas de subscrições terminadas.", exception);
		}
		advanceAll();
	}

	/**
	 * Cliente apagado: as encomendas por concluir (com ou sem subscrição) e as suas
	 * entregas por concluir saem; as concluídas ficam como histórico.
	 */
	@Transactional
	public void removeOpenWorkOf(UUID clientId, AuthenticatedUser actor) {
		removeOpenWork(orders.findByClientIdAndStatusNot(clientId, com.jolaju.backend.order.OrderStatus.CONCLUIDA),
				actor);
	}

	private void removeOpenWork(List<com.jolaju.backend.order.Order> open, AuthenticatedUser actor) {
		Instant now = Instant.now();
		UUID actorId = actor == null ? null : actor.id();
		for (var o : open) {
			deliveries.findByOrderId(o.getId()).ifPresent(d -> {
				if (d.getStatus() == DeliveryStatus.CONCLUIDA || d.getStatus() == DeliveryStatus.PARCIAL) return;
				links.deleteAll(links.findByDeliveryId(d.getId()));
				deliveries.delete(d);
				changes.record("DELIVERY", d.getId(), "DELETED",
						java.util.Map.of("id", d.getId(), "deletedAt", now), actorId, "sistema");
			});
			orders.delete(o);
			changes.record("ORDER", o.getId(), "DELETED",
					java.util.Map.of("id", o.getId(), "deletedAt", now), actorId, "sistema");
		}
	}

	/** Entregas canceladas por a subscrição ter terminado: não ficam nas listas. */
	private void removeCancelledOfEnded() {
		for (Subscription ended : subscriptions.findByStatus(SubscriptionStatus.ENCERRADA)) {
			for (SubscriptionDelivery link : links.findBySubscriptionIdOrderByScheduledOnAsc(ended.getId())) {
				deliveries.findById(link.getDeliveryId())
						.filter(d -> d.getStatus() == DeliveryStatus.CANCELADA)
						.ifPresent(d -> removeLinked(link, null));
			}
		}
	}

	/** Gera o ciclo seguinte das subscrições ativas cujo ciclo está a acabar. */
	@Scheduled(cron = "${jolaju.subscriptions.cron:0 15 * * * *}")
	public void renewDue() {
		LocalDate limit = LocalDate.now(LUANDA).plusDays(1);
		for (Subscription due : subscriptions.findByStatusAndCycleEndsOnLessThanEqual(SubscriptionStatus.ATIVA,
				limit)) {
			try {
				tx.executeWithoutResult(status -> {
					Subscription sub = find(due.getId());
					if (sub.getStatus() == SubscriptionStatus.ATIVA && !sub.getCycleEndsOn().isAfter(limit)
							&& createdInCycle(sub) >= cycleSize(sub) && openInCycle(sub).isEmpty()) {
						generateCycle(sub, LocalDate.now(LUANDA).isAfter(sub.getCycleEndsOn())
								? LocalDate.now(LUANDA) : sub.getCycleEndsOn(), null, "sistema");
					}
				});
			}
			catch (RuntimeException exception) {
				log.error("Falha ao renovar a subscrição {}.", due.getId(), exception);
			}
		}
	}

	// ------------------------------------------------------------------ Interno

	/** Abastecimentos do plano (+ grátis da promoção no 1.º ciclo). */
	private void generateCycle(Subscription sub, LocalDate start, AuthenticatedUser actor, String deviceId) {
		int free = sub.getCycleNumber() == 0 ? sub.getFreeRefills() : 0;
		int count = sub.getRefillsPerCycle() + free;
		sub.startCycle(start, count, Instant.now());
		subscriptions.save(sub);
		// Só a primeira: a seguinte nasce quando esta for entregue (advance).
		createRefill(sub, 0, start, actor, deviceId);
	}

	private void createRefill(Subscription sub, int index, LocalDate day, AuthenticatedUser actor,
			String deviceId) {
		boolean gratis = index >= sub.getRefillsPerCycle();
		String note = (gratis ? "Abastecimento grátis" : "Abastecimento " + (index + 1) + " de "
				+ sub.getRefillsPerCycle()) + " · ciclo " + sub.getCycleNumber();
		createDelivery(sub, day, gratis ? SubscriptionDelivery.GRATIS : SubscriptionDelivery.PLANO,
				sub.getBottlesPerRefill(), note, actor, deviceId);
	}

	// ------------------------------------------------------- Uma de cada vez

	/**
	 * Cada subscrição ativa tem no máximo uma entrega do plano por fazer.
	 * Quando a atual é entregue, cria a seguinte ({@code intervalDays} depois,
	 * nunca antes de hoje). As que estavam planeadas a mais são apagadas.
	 */
	@Scheduled(fixedDelayString = "${jolaju.subscriptions.advance-ms:60000}", initialDelay = 45000)
	public synchronized void advanceAll() {
		for (Subscription active : subscriptions.findByStatus(SubscriptionStatus.ATIVA)) {
			try {
				tx.executeWithoutResult(status -> advance(find(active.getId())));
			}
			catch (RuntimeException exception) {
				log.error("Falha ao avançar a subscrição {}.", active.getId(), exception);
			}
		}
	}

	private void advance(Subscription sub) {
		if (sub.getStatus() != SubscriptionStatus.ATIVA) return;
		List<SubscriptionDelivery> open = openInCycle(sub);
		if (open.size() > 1) {
			for (SubscriptionDelivery extra : open.subList(1, open.size())) {
				removeLinked(extra, null);
			}
			return;
		}
		if (!open.isEmpty()) return;
		int created = createdInCycle(sub);
		if (created >= cycleSize(sub)) return;
		// O intervalo (3 em 3, 5 em 5) conta a partir do dia em que a anterior
		// foi mesmo feita; uma entrega feita com atraso empurra a seguinte, para
		// nunca haver duas seguidas com menos dias do que o plano.
		LocalDate last = links.findBySubscriptionIdAndCycleNumber(sub.getId(), sub.getCycleNumber()).stream()
				.filter(l -> !SubscriptionDelivery.EXTRA.equals(l.getKind()))
				.map(l -> deliveries.findById(l.getDeliveryId())
						.map(d -> d.getCompletedAt() == null ? l.getScheduledOn()
								: d.getCompletedAt().atZone(LUANDA).toLocalDate())
						.orElse(l.getScheduledOn()))
				.max(Comparator.naturalOrder())
				.orElse(sub.getCycleStartsOn());
		LocalDate next = created == 0 ? last : last.plusDays(sub.getIntervalDays());
		LocalDate today = LocalDate.now(LUANDA);
		createRefill(sub, created, next.isBefore(today) ? today : next, null, "sistema");
	}

	private int cycleSize(Subscription sub) {
		return sub.getRefillsPerCycle() + (sub.getCycleNumber() == 1 ? sub.getFreeRefills() : 0);
	}

	/** Entregas do plano (sem extras) do ciclo atual que ainda existem. */
	private int createdInCycle(Subscription sub) {
		int n = 0;
		for (SubscriptionDelivery l : links.findBySubscriptionIdAndCycleNumber(sub.getId(), sub.getCycleNumber())) {
			if (!SubscriptionDelivery.EXTRA.equals(l.getKind()) && deliveries.findById(l.getDeliveryId()).isPresent()) {
				n++;
			}
		}
		return n;
	}

	/** Entregas do plano por fazer no ciclo atual, da mais próxima para a mais distante. */
	private List<SubscriptionDelivery> openInCycle(Subscription sub) {
		return links.findBySubscriptionIdAndCycleNumber(sub.getId(), sub.getCycleNumber()).stream()
				.filter(l -> !SubscriptionDelivery.EXTRA.equals(l.getKind()))
				.filter(l -> deliveries.findById(l.getDeliveryId()).filter(SubscriptionService::isOpen).isPresent())
				.sorted(Comparator.comparing(SubscriptionDelivery::getScheduledOn))
				.toList();
	}

	private static boolean isOpen(Delivery d) {
		return d.getStatus() != DeliveryStatus.CONCLUIDA && d.getStatus() != DeliveryStatus.PARCIAL
				&& d.getStatus() != DeliveryStatus.CANCELADA;
	}

	/** Apaga (soft delete) a entrega e a encomenda da ligação, e a própria ligação. */
	private void removeLinked(SubscriptionDelivery link, AuthenticatedUser actor) {
		Instant now = Instant.now();
		UUID actorId = actor == null ? null : actor.id();
		deliveries.findById(link.getDeliveryId()).ifPresent(d -> {
			deliveries.delete(d);
			changes.record("DELIVERY", d.getId(), "DELETED",
					java.util.Map.of("id", d.getId(), "deletedAt", now), actorId, "sistema");
		});
		orders.findById(link.getOrderId()).ifPresent(o -> {
			orders.delete(o);
			changes.record("ORDER", o.getId(), "DELETED",
					java.util.Map.of("id", o.getId(), "deletedAt", now), actorId, "sistema");
		});
		links.delete(link);
	}

	private void createDelivery(Subscription sub, LocalDate day, String kind, int bottles, String note,
			AuthenticatedUser actor, String deviceId) {
		Client client = clients.findById(sub.getClientId())
				.orElseThrow(() -> ApiException.notFound("CLIENT_NOT_FOUND", "Cliente não encontrado."));
		// Valor de referência de cada abastecimento (já pago pela subscrição).
		BigDecimal unit = sub.getRefillsPerCycle() == 0 ? BigDecimal.ZERO
				: sub.getPrice().divide(BigDecimal.valueOf((long) sub.getRefillsPerCycle() * bottles), 2,
						RoundingMode.HALF_UP);
		if (!SubscriptionDelivery.PLANO.equals(kind) || unit.signum() <= 0) unit = new BigDecimal("0.01");
		OrderResponse order = orderService.create(new OrderRequest(client.getId(), address(client), null,
				"Subscrição · " + note, OrderSource.SISTEMA,
				List.of(new OrderItemRequest(null, ITEM, bottles, unit))), actor, deviceId);
		Instant when = day.atTime(DELIVERY_TIME).atZone(LUANDA).toInstant();
		DeliveryResponse delivery = deliveryService.create(new DeliveryRequest(order.id(), null, when, note), actor,
				deviceId);
		links.save(new SubscriptionDelivery(sub.getId(), sub.getCycleNumber(), kind, day, order.id(),
				delivery.id(), Instant.now()));
	}

	private static String address(Client c) {
		StringBuilder sb = new StringBuilder("Quadra ").append(c.getBlock());
		if (StringUtils.hasText(c.getBuilding())) {
			boolean building = c.getResidenceType() != null
					&& ("PREDIO".equals(c.getResidenceType().name()) || "APARTAMENTO".equals(c.getResidenceType().name()));
			sb.append(building ? " · Prédio " : " · Casa ").append(c.getBuilding());
			if (building && StringUtils.hasText(c.getApartment())) sb.append(" · Apt ").append(c.getApartment());
		}
		return sb.toString();
	}

	/** Apaga o plano: sai das listas; as subscrições já feitas guardam os valores do plano. */
	@Transactional
	public boolean deletePlan(UUID id) {
		return plans.findById(id).map(p -> {
			plans.delete(p);
			return true;
		}).orElse(false);
	}

	@Transactional
	public boolean deletePromotion(UUID id) {
		return promotions.findById(id).map(p -> {
			promotions.delete(p);
			return true;
		}).orElse(false);
	}

	/** Apaga a subscrição; se estiver ativa, termina-a antes (cancela as entregas futuras). */
	@Transactional
	public boolean delete(UUID id, AuthenticatedUser actor, String deviceId) {
		Subscription sub = subscriptions.findById(id).orElse(null);
		if (sub == null) {
			return false;
		}
		if (sub.getStatus() == SubscriptionStatus.ATIVA) {
			end(id, new EndRequest("Subscrição apagada"), actor, deviceId);
		}
		subscriptions.delete(subscriptions.findById(id).orElseThrow());
		return true;
	}

	/** Cliente apagado: termina a subscrição ativa dele. */
	@Transactional
	public void endActiveFor(UUID clientId, AuthenticatedUser actor, String deviceId) {
		subscriptions.findFirstByClientIdAndStatus(clientId, SubscriptionStatus.ATIVA)
				.ifPresent(s -> end(s.getId(), new EndRequest("Cliente apagado"), actor, deviceId));
	}

	private Subscription find(UUID id) {
		return subscriptions.findById(id)
				.orElseThrow(() -> ApiException.notFound("SUBSCRIPTION_NOT_FOUND", "Subscrição não encontrada."));
	}

	private SubscriptionResponse toResponse(Subscription s) {
		String planName = plans.findById(s.getPlanId()).map(Plan::getName).orElse("");
		String promoName = s.getPromotionId() == null ? null
				: promotions.findById(s.getPromotionId()).map(Promotion::getName).orElse(null);
		List<SubscriptionDelivery> cycle = links.findBySubscriptionIdAndCycleNumber(s.getId(), s.getCycleNumber());
		int done = 0;
		LocalDate next = null;
		for (SubscriptionDelivery link : cycle) {
			Delivery d = deliveries.findById(link.getDeliveryId()).orElse(null);
			if (d == null) continue;
			if (d.getStatus() == DeliveryStatus.CONCLUIDA || d.getStatus() == DeliveryStatus.PARCIAL) {
				done++;
			}
			else if (d.getStatus() != DeliveryStatus.CANCELADA
					&& (next == null || link.getScheduledOn().isBefore(next))) {
				next = link.getScheduledOn();
			}
		}
		return new SubscriptionResponse(s.getId(), s.getClientId(), s.getPlanId(), planName, s.getPromotionId(),
				promoName, s.getStatus(), s.getStartsOn(), s.getCycleNumber(), s.getCycleStartsOn(),
				s.getCycleEndsOn(), s.getRefillsPerCycle(), s.getFreeRefills(), s.getIntervalDays(),
				s.getBottlesPerRefill(), s.getPlanPrice(), s.getDiscountPercent(), s.getPrice(), cycle.size(), done,
				next, s.getEndReason(), s.getEndedAt());
	}
}
