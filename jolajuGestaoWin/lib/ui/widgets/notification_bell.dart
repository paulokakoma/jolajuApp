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
  });

  /// Alerta persistido no servidor (permite marcar como lido / silenciar).
  final String? alertId;
  final bool read;
  final SemanticTone tone;
  final IconData icon;
  final String title;
  final String subtitle;
  final GestaoSection section;
}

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
                  section: GestaoSection.finance,
                ),
            ...notices.where((n) => n.section != GestaoSection.finance),
          ];
        } catch (_) {
          // Servidor indisponível: mantém os alertas calculados localmente.
        }
      }
      if (!mounted) return;
      setState(() => _notices = notices);
    } catch (_) {
      // Sem base local disponível: mantém a lista anterior.
    }
  }

  Future<void> _markRead(_Notice notice) async {
    final api = context.read<AppDependencies>().api;
    try {
      await api.readAlert(notice.alertId!);
    } catch (_) {}
    await _load();
  }

  Future<void> _silence(_Notice notice) async {
    _menu.close();
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Silenciar alerta'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Justificação *',
            hintText: 'Ex.: pagamento combinado para dia 15',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) Navigator.of(dialogContext).pop(text);
            },
            child: const Text('Silenciar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason == null || !mounted) return;
    try {
      await context.read<AppDependencies>().api.silenceAlert(notice.alertId!, reason);
    } catch (_) {}
    await _load();
  }

  List<_Notice> _build(DashboardData data, int syncAttention) {
    final now = DateTime.now().toUtc();
    final today = Formats.isoDate(now);
    return [
      for (final p in data.openPayables)
        if (p.effectiveStatus == PayableStatus.vencida)
          _Notice(
            tone: SemanticTone.danger,
            icon: Icons.warning_amber_rounded,
            title: '${p.name} está vencida',
            subtitle:
                '${Formats.money(p.outstanding)} · '
                'venceu a ${Formats.date(p.dueDate)} · ${p.payee}',
            section: GestaoSection.finance,
          ),
      for (final p in data.openPayables)
        if (p.effectiveStatus == PayableStatus.aVencer)
          _Notice(
            tone: SemanticTone.warning,
            icon: Icons.notifications_active_outlined,
            title: '${p.name} vence a ${Formats.date(p.dueDate)}',
            subtitle: '${Formats.money(p.outstanding)} · ${p.payee}',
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
      if (data.lateDeliveries > 0)
        _Notice(
          tone: SemanticTone.warning,
          icon: Icons.schedule,
          title: data.lateDeliveries == 1
              ? '1 entrega em atraso'
              : '${data.lateDeliveries} entregas em atraso',
          subtitle: 'Agendadas para dias anteriores e ainda por fazer',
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
    required this.onRead,
    required this.onSilence,
  });

  final List<_Notice> notices;
  final ValueChanged<_Notice> onOpen;
  final ValueChanged<_Notice> onRead;
  final ValueChanged<_Notice> onSilence;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);

    return SizedBox(
      width: 360,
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
            child: Text(
              'Notificações',
              style: theme.textTheme.titleMedium?.copyWith(
                color: tokens.textStrong,
              ),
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
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x1),
                itemCount: notices.length,
                separatorBuilder: (_, _) =>
                    Divider(height: 1, color: tokens.borderSubtle),
                itemBuilder: (context, i) => _NoticeTile(
                  notice: notices[i],
                  onTap: () => onOpen(notices[i]),
                  onRead: () => onRead(notices[i]),
                  onSilence: () => onSilence(notices[i]),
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
    final (bg, fg) = switch (notice.tone) {
      SemanticTone.danger => (tokens.dangerContainer, tokens.onDangerContainer),
      _ => (tokens.warningContainer, tokens.onWarningContainer),
    };

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: JolajuSpacing.x4,
          vertical: JolajuSpacing.x3,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: JolajuRadius.allSm,
              ),
              child: Icon(notice.icon, size: 18, color: fg),
            ),
            const SizedBox(width: JolajuSpacing.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    notice.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: notice.read ? tokens.textMuted : tokens.textStrong,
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
            if (notice.alertId != null)
              PopupMenuButton<String>(
                tooltip: 'Opções do alerta',
                icon: Icon(Icons.more_vert, size: 18, color: tokens.textMuted),
                onSelected: (value) =>
                    value == 'read' ? onRead() : onSilence(),
                itemBuilder: (_) => [
                  if (!notice.read)
                    const PopupMenuItem(value: 'read', child: Text('Marcar como lido')),
                  const PopupMenuItem(value: 'silence', child: Text('Silenciar…')),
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
    );
  }
}
