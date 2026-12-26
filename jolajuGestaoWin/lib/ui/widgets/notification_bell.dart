import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/delivery.dart';
import '../../data/models/finance.dart';
import '../../data/repositories/dashboard_repository.dart';
import '../../data/sync/sync_service.dart';
import '../shell/app_shell.dart';
import 'confirm_dialog.dart';
import 'status_chip.dart';

/// Uma notificação: algo que precisa de ação, com o ecrã onde se resolve.
class _Notice {
  const _Notice({
    required this.tone,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.section,
    this.alertId,
    this.read = false,
    this.amount,
  });

  /// Valor em AOA, quando o há (contas a pagar).
  final double? amount;

  /// Alerta persistido no servidor (permite marcar como lido / silenciar).
  final String? alertId;
  final bool read;
  final SemanticTone tone;
  final IconData icon;
  final String title;
  final String subtitle;
  final GestaoSection section;

  /// Identifica um aviso calculado no computador (para lembrar se foi visto).
  String get key => '${section.name}|$title|$subtitle';

  _Notice asRead() => _Notice(
    tone: tone,
    icon: icon,
    title: title,
    subtitle: subtitle,
    section: section,
    alertId: alertId,
    read: true,
    amount: amount,
  );
}

/// Avisos locais já vistos (guardados nas definições deste computador).
const _seenKey = 'notifications.seen';

/// Sino de notificações da barra superior.
///
/// Mostra o que precisa de ação, por prioridade: contas vencidas, contas a
/// vencer, entregas falhadas hoje, entregas em atraso e registos recusados na
/// sincronização. Recarrega quando os dados mudam ([refreshKey]) ou quando
/// termina uma sincronização.
class NotificationBell extends StatefulWidget {
  const NotificationBell({
    super.key,
    required this.refreshKey,
    required this.onNavigate,
  });

  final int refreshKey;
  final ValueChanged<GestaoSection> onNavigate;

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  final _menu = MenuController();
  List<_Notice> _notices = const [];
  DateTime? _seenSyncAt;
  int _seenAttention = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(NotificationBell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshKey != widget.refreshKey) _load();
  }

  Future<void> _load() async {
    final deps = context.read<AppDependencies>();
    try {
      final data = await deps.dashboard.load();
      var notices = _build(data, deps.sync.attentionCount);
      // Com sessão, as contas a pagar vêm dos alertas do servidor (estado
      // lido/silenciado partilhado); sem ligação, fica o cálculo local.
      if (deps.api.hasSession) {
        try {
          final alerts = await deps.api.alerts();
          notices = [
            for (final a in alerts)
              if (a['status'] != 'SILENCIADO')
                _Notice(
                  alertId: a['id']?.toString(),
                  read: a['status'] == 'LIDO',
                  tone: a['type'] == 'CONTA_VENCIDA'
                      ? SemanticTone.danger
                      : SemanticTone.warning,
                  icon: a['type'] == 'CONTA_VENCIDA'
                      ? Icons.warning_amber_rounded
                      : Icons.notifications_active_outlined,
                  title: a['title']?.toString() ?? '',
                  subtitle: a['message']?.toString() ?? '',
                  amount: (a['amount'] as num?)?.toDouble(),
                  section: GestaoSection.finance,
                ),
            ...notices.where((n) => n.section != GestaoSection.finance),
          ];
        } catch (_) {
          // Servidor indisponível: mantém os alertas calculados localmente.
        }
      }
      // Avisos locais já vistos contam como lidos.
      final seen = await _seen();
      notices = [
        for (final n in notices)
          n.alertId == null && seen.contains(n.key) ? n.asRead() : n,
      ];
      if (!mounted) return;
      // Os por ler primeiro, mantendo a prioridade dentro de cada grupo.
      final unread = notices.where((n) => !n.read);
      final read = notices.where((n) => n.read);
      setState(() => _notices = [...unread, ...read]);
    } catch (_) {
      // Sem base local disponível: mantém a lista anterior.
    }
  }

  Future<Set<String>> _seen() async {
    try {
      final raw = await context.read<AppDependencies>().settings.get(_seenKey);
      if (raw == null) return {};
      return {for (final k in jsonDecode(raw) as List) k.toString()};
    } catch (_) {
      return {};
    }
  }

  /// Marca como lidos (servidor ou computador) sem recarregar.
  Future<void> _remember(Iterable<_Notice> notices) async {
    final deps = context.read<AppDependencies>();
    final local = <String>{};
    for (final n in notices) {
      if (n.read) continue;
      if (n.alertId != null) {
        try {
          await deps.api.readAlert(n.alertId!);
        } catch (_) {}
      } else {
        local.add(n.key);
      }
    }
    if (local.isEmpty) return;
    // Só guarda os avisos que ainda existem (a lista não cresce sem fim).
    final current = {for (final n in _notices) n.key};
    final seen = (await _seen()).where(current.contains).toSet()..addAll(local);
    await deps.settings.set(_seenKey, jsonEncode(seen.toList()));
  }

  Future<void> _markRead(_Notice notice) async {
    await _remember([notice]);
    await _load();
  }

  Future<void> _markAllRead() async {
    await _remember(_notices);
    await _load();
  }

  /// Fechar o sino: o que estava à vista fica lido.
  Future<void> _onClosed() async {
    await _remember(_notices);
    if (mounted) await _load();
  }

  Future<void> _silence(_Notice notice) async {
    _menu.close();
    final reason = await showReasonDialog(
      context,
      title: 'Silenciar alerta?',
      message:
          'O alerta "${notice.title}" deixa de aparecer. A justificação fica '
          'registada com o seu nome e a data de hoje.',
      confirmLabel: 'Silenciar alerta',
      reasonLabel: 'Justificação',
      destructive: false,
    );
    if (reason == null || !mounted) return;
    try {
      await context.read<AppDependencies>().api.silenceAlert(
        notice.alertId!,
        reason,
      );
    } catch (_) {}
    await _load();
  }

  List<_Notice> _build(DashboardData data, int syncAttention) {
    final now = DateTime.now().toUtc();
    // Uma por cliente (só a próxima conta), da mais antiga para a mais recente.
    final late =
        data.todayDeliveries
            .where((d) => d.deadlineAt(now) == DeliveryDeadline.expired)
            .toList()
          ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
    final dueToday = data.todayDeliveries
        .where((d) => d.deadlineAt(now) == DeliveryDeadline.expiring)
        .toList();
    String ago(Delivery d) {
      final days = DateTime(now.year, now.month, now.day)
          .difference(
            DateTime(
              d.scheduledAt.toLocal().year,
              d.scheduledAt.toLocal().month,
              d.scheduledAt.toLocal().day,
            ),
          )
          .inDays;
      return days <= 1 ? 'ontem' : 'há $days dias';
    }

    final today = Formats.isoDate(now);
    return [
      for (final p in data.openPayables)
        if (p.effectiveStatus == PayableStatus.vencida)
          _Notice(
            tone: SemanticTone.danger,
            icon: Icons.warning_amber_rounded,
            title: p.name,
            subtitle:
                'Vencida ${Formats.relative(p.dueDate)} · '
                '${Formats.date(p.dueDate)}',
            amount: p.outstanding,
            section: GestaoSection.finance,
          ),
      for (final p in data.openPayables)
        if (p.effectiveStatus == PayableStatus.aVencer)
          _Notice(
            tone: SemanticTone.warning,
            icon: Icons.notifications_active_outlined,
            title: p.name,
            subtitle: 'Vence a ${Formats.date(p.dueDate)} · ${p.payee}',
            amount: p.outstanding,
            section: GestaoSection.finance,
          ),
      for (final d in data.todayDeliveries)
        if (d.status == DeliveryStatus.falhada &&
            Formats.isoDate(d.scheduledAt) == today)
          _Notice(
            tone: SemanticTone.danger,
            icon: Icons.error_outline,
            title: 'Entrega ${d.code} falhou',
            subtitle: [
              if (d.clientName.isNotEmpty) d.clientName,
              if (d.notes != null && d.notes!.isNotEmpty) d.notes!,
            ].join(' · '),
            section: GestaoSection.deliveries,
          ),
      // Prazo das entregas: expira às 23:59 do dia agendado.
      for (final d in late)
        _Notice(
          tone: SemanticTone.danger,
          icon: Icons.event_busy_outlined,
          title: 'Entrega atrasada: ${d.clientName}',
          subtitle:
              'Era para ${Formats.date(d.scheduledAt)} (${ago(d)}) e ainda '
              'não foi feita',
          section: GestaoSection.deliveries,
        ),
      if (dueToday.isNotEmpty)
        _Notice(
          tone: SemanticTone.warning,
          icon: Icons.alarm_rounded,
          title: dueToday.length == 1
              ? 'Entrega de hoje: ${dueToday.first.clientName}'
              : '${dueToday.length} entregas para hoje',
          subtitle: dueToday.length == 1
              ? 'Por fazer até às 23:59'
              : '${dueToday.map((d) => d.clientName).join(', ')} · até às 23:59',
          section: GestaoSection.deliveries,
        ),
      if (syncAttention > 0)
        _Notice(
          tone: SemanticTone.warning,
          icon: Icons.sync_problem_outlined,
          title: syncAttention == 1
              ? '1 registo recusado pelo servidor'
              : '$syncAttention registos recusados pelo servidor',
          subtitle: 'Reveja e reenvie no ecrã Sincronização',
          section: GestaoSection.sync,
        ),
    ];
  }

  void _open(_Notice notice) {
    _menu.close();
    widget.onNavigate(notice.section);
  }

  @override
  Widget build(BuildContext context) {
    // Recarrega depois de cada sincronização ou mudança na fila.
    final sync = context.watch<SyncController>();
    if (sync.lastSyncedAt != _seenSyncAt ||
        sync.attentionCount != _seenAttention) {
      _seenSyncAt = sync.lastSyncedAt;
      _seenAttention = sync.attentionCount;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }

    final tokens = JolajuTokens.of(context);
    final count = _notices.where((n) => !n.read).length;
    final urgent = _notices.any((n) => n.tone == SemanticTone.danger);

    return MenuAnchor(
      controller: _menu,
      onClose: _onClosed,
      alignmentOffset: const Offset(-300, 8),
      style: MenuStyle(
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: JolajuRadius.allLg,
            side: BorderSide(color: tokens.borderSubtle),
          ),
        ),
      ),
      menuChildren: [
        _Panel(
          notices: _notices,
          onOpen: _open,
          onReadAll: _markAllRead,
          onRead: _markRead,
          onSilence: _silence,
        ),
      ],
      builder: (context, controller, _) => IconButton(
        tooltip: count == 0
            ? 'Notificações: tudo em dia'
            : count == 1
            ? '1 notificação'
            : '$count notificações',
        onPressed: () {
          if (controller.isOpen) {
            controller.close();
          } else {
            _load();
            controller.open();
          }
        },
        icon: Badge(
          isLabelVisible: count > 0,
          label: Text(count > 99 ? '99+' : '$count'),
          backgroundColor: urgent ? tokens.danger : tokens.warning,
          child: Icon(
            count > 0
                ? Icons.notifications_active_outlined
                : Icons.notifications_none_rounded,
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.notices,
    required this.onOpen,
    required this.onReadAll,
    required this.onRead,
    required this.onSilence,
  });

  final List<_Notice> notices;
  final ValueChanged<_Notice> onOpen;
  final VoidCallback onReadAll;
  final ValueChanged<_Notice> onRead;
  final ValueChanged<_Notice> onSilence;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);

    final unread = notices.where((n) => !n.read).length;

    return SizedBox(
      width: 400,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              JolajuSpacing.x4,
              JolajuSpacing.x4,
              JolajuSpacing.x4,
              JolajuSpacing.x3,
            ),
            child: Row(
              children: [
                Text(
                  'Alertas',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: tokens.textStrong,
                  ),
                ),
                if (unread > 0) ...[
                  const SizedBox(width: JolajuSpacing.x2),
                  StatusChip(
                    label: '$unread por ler',
                    tone: SemanticTone.danger,
                  ),
                ],
                const Spacer(),
                if (notices.any((n) => !n.read))
                  TextButton(
                    onPressed: onReadAll,
                    child: const Text('Marcar como lidos'),
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: tokens.borderSubtle),
          if (notices.isEmpty)
            Padding(
              padding: const EdgeInsets.all(JolajuSpacing.x6),
              child: Column(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 32,
                    color: tokens.success,
                  ),
                  const SizedBox(height: JolajuSpacing.x2),
                  Text(
                    'Está tudo em dia',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: tokens.textStrong,
                    ),
                  ),
                  const SizedBox(height: JolajuSpacing.x1),
                  Text(
                    'Sem contas vencidas, entregas falhadas ou registos recusados.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.textMuted,
                    ),
                  ),
                ],
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              // Coluna com scroll (não uma lista preguiçosa): o menu precisa de
              // medir o conteúdo para se posicionar.
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < notices.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: tokens.borderSubtle),
                      _NoticeTile(
                        notice: notices[i],
                        onTap: () => onOpen(notices[i]),
                        onRead: () => onRead(notices[i]),
                        onSilence: () => onSilence(notices[i]),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NoticeTile extends StatelessWidget {
  const _NoticeTile({
    required this.notice,
    required this.onTap,
    required this.onRead,
    required this.onSilence,
  });

  final _Notice notice;
  final VoidCallback onTap;
  final VoidCallback onRead;
  final VoidCallback onSilence;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final dot = ToneColors.of(context, notice.tone).base;

    return Material(
      color: notice.read ? Colors.transparent : tokens.surfaceSubtle,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: JolajuSpacing.x4,
            vertical: JolajuSpacing.x3,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                ),
              ),
              const SizedBox(width: JolajuSpacing.x3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notice.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: notice.read
                            ? tokens.textMuted
                            : tokens.textStrong,
                        fontWeight: notice.read ? FontWeight.w400 : null,
                      ),
                    ),
                    if (notice.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        notice.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (notice.amount != null) ...[
                const SizedBox(width: JolajuSpacing.x3),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      Formats.money(notice.amount!, withSymbol: false),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: tokens.textStrong,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      'AOA',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: tokens.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
              if (notice.alertId != null)
                PopupMenuButton<String>(
                  tooltip: 'Opções do alerta',
                  icon: Icon(
                    Icons.more_vert,
                    size: 18,
                    color: tokens.textMuted,
                  ),
                  onSelected: (value) =>
                      value == 'read' ? onRead() : onSilence(),
                  itemBuilder: (_) => [
                    if (!notice.read)
                      const PopupMenuItem(
                        value: 'read',
                        child: Text('Marcar como lido'),
                      ),
                    const PopupMenuItem(
                      value: 'silence',
                      child: Text('Silenciar…'),
                    ),
                  ],
                )
              else
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: tokens.textMuted,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
