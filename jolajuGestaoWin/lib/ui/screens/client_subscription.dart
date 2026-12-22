import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/api/api_error.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/client.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/jolaju_snackbar.dart';
import '../widgets/section_card.dart';

/// Subscrição do cliente: ao subscrever, o servidor planeia as entregas do
/// ciclo (sem entregador; a gestão atribui) e renova-as até ser terminada.
class ClientSubscriptionCard extends StatefulWidget {
  const ClientSubscriptionCard({
    super.key,
    required this.client,
    required this.onChanged,
  });

  final Client client;
  final VoidCallback onChanged;

  @override
  State<ClientSubscriptionCard> createState() => _ClientSubscriptionCardState();
}

class _ClientSubscriptionCardState extends State<ClientSubscriptionCard> {
  Map<String, dynamic>? _active;
  List<Map<String, dynamic>> _ended = const [];
  bool _loaded = false;
  bool _online = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final api = context.read<AppDependencies>().catalog;
    // Offline-first: lê sempre a cópia local.
    const online = true;
    Map<String, dynamic>? active;
    final ended = <Map<String, dynamic>>[];
    if (online) {
      try {
        final subs = await api.subscriptionsOf(widget.client.id);
        for (final s in subs) {
          if (s['status'] == 'ATIVA') {
            active = s;
          } else {
            ended.add(s);
          }
        }
      } on ApiException {
        // Servidor indisponível.
      }
    }
    if (!mounted) return;
    setState(() {
      _active = active;
      _ended = ended;
      _online = online;
      _loaded = true;
    });
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      // As entregas geradas chegam à base local.
      if (!mounted) return;
      unawaited(context.read<AppDependencies>().sync.refreshCounts());
      if (!mounted) return;
      showJolajuSnack(context, done);
      widget.onChanged();
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      showJolajuSnack(context, e.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _subscribe() async {
    final api = context.read<AppDependencies>().catalog;
    List<Map<String, dynamic>> plans;
    List<Map<String, dynamic>> promos;
    try {
      plans = (await api.listPlans())
          .where((p) => p['active'] != false)
          .toList();
      promos = (await api.listPromotions())
          .where((p) => p['active'] != false)
          .toList();
    } on ApiException catch (e) {
      if (!mounted) return;
      showJolajuSnack(context, e.message, icon: Icons.error_outline_rounded);
      return;
    }
    if (!mounted) return;
    if (plans.isEmpty) {
      showJolajuSnack(context, 'Crie primeiro um plano em Configurações.');
      return;
    }
    final choice = await showDialog<_SubscribeChoice>(
      context: context,
      builder: (_) => _SubscribeDialog(
        clientName: widget.client.name,
        plans: plans,
        promotions: promos,
      ),
    );
    if (choice == null || !mounted) return;
    await _run(
      () => api.subscribe(
        clientId: widget.client.id,
        planId: choice.planId,
        promotionId: choice.promotionId,
        startsOn: choice.start,
      ),
      'Subscrição criada; as entregas do ciclo foram planeadas.',
    );
  }

  Future<void> _extra() async {
    final sub = _active;
    if (sub == null) return;
    final result = await showDialog<(DateTime, int)>(
      context: context,
      builder: (_) => _ExtraDialog(
        bottles: (sub['bottlesPerRefill'] as num?)?.toInt() ?? 1,
      ),
    );
    if (result == null || !mounted) return;
    final api = context.read<AppDependencies>().catalog;
    await _run(
      () => api.extraDelivery(sub['id'].toString(), result.$1, result.$2),
      'Entrega extra agendada para ${Formats.date(result.$1)}.',
    );
  }

  Future<void> _end() async {
    final sub = _active;
    if (sub == null) return;
    final reason = await showReasonDialog(
      context,
      title: 'Terminar a subscrição de ${widget.client.name}?',
      message:
          'O cliente não renovou: as entregas futuras ainda por fazer são '
          'canceladas e o ciclo deixa de se renovar.',
      confirmLabel: 'Terminar subscrição',
      reasonLabel: 'Motivo',
    );
    if (reason == null || !mounted) return;
    final api = context.read<AppDependencies>().catalog;
    await _run(
      () => api.endSubscription(sub['id'].toString(), reason),
      'Subscrição terminada.',
    );
  }

  Future<void> _delete(Map<String, dynamic> sub) async {
    final active = sub['status'] == 'ATIVA';
    final ok = await showConfirmDialog(
      context,
      title: 'Apagar a subscrição ${sub['planName'] ?? ''}?',
      message: active
          ? 'A subscrição termina (as entregas futuras são canceladas) e '
                'deixa de aparecer. As entregas já feitas ficam.'
          : 'Deixa de aparecer no histórico do cliente. As entregas já '
                'feitas ficam.',
      confirmLabel: 'Apagar subscrição',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final api = context.read<AppDependencies>().catalog;
    await _run(
      () => api.deleteSubscription(sub['id'].toString()),
      'Subscrição apagada.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: tokens.textMuted);
    final strong = theme.textTheme.titleSmall?.copyWith(
      color: tokens.textStrong,
    );
    final sub = _active;

    Widget body;
    Widget? trailing;
    if (!_loaded) {
      body = const LinearProgressIndicator();
    } else if (!_online) {
      body = Text(
        'As subscrições são geridas no servidor; ficam disponíveis quando '
        'houver ligação.',
        style: muted,
      );
    } else if (sub == null) {
      body = Text('Este cliente não tem subscrição ativa.', style: muted);
      trailing = FilledButton.icon(
        onPressed: _busy ? null : _subscribe,
        icon: const Icon(Icons.add_rounded, size: 18),
        label: const Text('Subscrever plano'),
      );
    } else {
      final done = (sub['doneInCycle'] as num?)?.toInt() ?? 0;
      final total = (sub['deliveriesInCycle'] as num?)?.toInt() ?? 0;
      final next = DateTime.tryParse(sub['nextDelivery']?.toString() ?? '');
      final ends = DateTime.tryParse(sub['cycleEndsOn']?.toString() ?? '');
      final discount = (sub['discountPercent'] as num?)?.toDouble() ?? 0;
      final promo = sub['promotionName']?.toString();
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${sub['planName']} · ${Formats.money((sub['price'] as num?)?.toDouble() ?? 0)}'
            '${promo != null ? ' · $promo${discount > 0 ? ' (−${discount.toStringAsFixed(0)}%)' : ''}' : ''}',
            style: strong,
          ),
          const SizedBox(height: JolajuSpacing.x1),
          Text(
            '${sub['refillsPerCycle']} abastecimentos de ${sub['intervalDays']} em '
            '${sub['intervalDays']} dias · ciclo ${sub['cycleNumber']} até '
            '${Formats.date(ends)}',
            style: muted,
          ),
          const SizedBox(height: JolajuSpacing.x3),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : done / total,
              minHeight: 8,
            ),
          ),
          const SizedBox(height: JolajuSpacing.x2),
          Text(
            '$done de $total entregas feitas neste ciclo'
            '${next != null ? ' · próxima a ${Formats.date(next)}' : ''}',
            style: muted,
          ),
        ],
      );
      trailing = Wrap(
        spacing: JolajuSpacing.x2,
        children: [
          OutlinedButton.icon(
            onPressed: _busy ? null : _extra,
            icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
            label: const Text('Entrega extra'),
          ),
          TextButton(
            onPressed: _busy ? null : _end,
            child: const Text('Terminar'),
          ),
          TextButton(
            onPressed: _busy ? null : () => _delete(sub),
            style: TextButton.styleFrom(foregroundColor: JolajuColors.danger),
            child: const Text('Apagar'),
          ),
        ],
      );
    }
    if (_loaded && _ended.isNotEmpty) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          body,
          const SizedBox(height: JolajuSpacing.x4),
          Text('Anteriores', style: strong),
          for (final old in _ended)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${old['planName'] ?? ''} · terminada '
                    '${Formats.date(DateTime.tryParse(old['endedAt']?.toString() ?? ''))}',
                    style: muted,
                  ),
                ),
                TextButton(
                  onPressed: _busy ? null : () => _delete(old),
                  style: TextButton.styleFrom(
                    foregroundColor: JolajuColors.danger,
                  ),
                  child: const Text('Apagar'),
                ),
              ],
            ),
        ],
      );
    }

    return SectionCard(
      title: 'Subscrição',
      subtitle: 'As entregas do ciclo são planeadas e renovadas sozinhas',
      trailing: trailing,
      child: body,
    );
  }
}

class _SubscribeChoice {
  const _SubscribeChoice(this.planId, this.promotionId, this.start);

  final String planId;
  final String? promotionId;
  final DateTime start;
}

class _SubscribeDialog extends StatefulWidget {
  const _SubscribeDialog({
    required this.clientName,
    required this.plans,
    required this.promotions,
  });

  final String clientName;
  final List<Map<String, dynamic>> plans;
  final List<Map<String, dynamic>> promotions;

  @override
  State<_SubscribeDialog> createState() => _SubscribeDialogState();
}

class _SubscribeDialogState extends State<_SubscribeDialog> {
  late String _planId = widget.plans.first['id'].toString();
  String? _promoId;
  DateTime _start = DateTime.now();

  bool _promoValid(Map<String, dynamic> p) {
    final day = DateTime(_start.year, _start.month, _start.day);
    final from = DateTime.tryParse(p['startsOn']?.toString() ?? '');
    final to = DateTime.tryParse(p['endsOn']?.toString() ?? '');
    return (from == null || !day.isBefore(from)) &&
        (to == null || !day.isAfter(to));
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plans.firstWhere((p) => p['id'].toString() == _planId);
    final promos = widget.promotions.where(_promoValid).toList();
    if (_promoId != null &&
        !promos.any((p) => p['id'].toString() == _promoId)) {
      _promoId = null;
    }
    final promo = _promoId == null
        ? null
        : promos.firstWhere((p) => p['id'].toString() == _promoId);
    final pct = (promo?['discountPercent'] as num?)?.toDouble() ?? 0;
    final free = (promo?['freeRefills'] as num?)?.toInt() ?? 0;
    final price =
        ((plan['price'] as num?)?.toDouble() ?? 0) * (100 - pct) / 100;
    final refills = (plan['refillsPerCycle'] as num?)?.toInt() ?? 0;
    final interval = (plan['intervalDays'] as num?)?.toInt() ?? 0;

    return AlertDialog(
      title: Text('Subscrição de ${widget.clientName}'),
      content: SizedBox(
        width: JolajuSizes.dialogSm,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _planId,
              decoration: const InputDecoration(labelText: 'Plano'),
              items: [
                for (final p in widget.plans)
                  DropdownMenuItem(
                    value: p['id'].toString(),
                    child: Text(p['name'].toString()),
                  ),
              ],
              onChanged: (v) => setState(() => _planId = v ?? _planId),
            ),
            const SizedBox(height: JolajuSpacing.x3),
            DropdownButtonFormField<String?>(
              initialValue: _promoId,
              decoration: const InputDecoration(labelText: 'Promoção'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Sem promoção'),
                ),
                for (final p in promos)
                  DropdownMenuItem<String?>(
                    value: p['id'].toString(),
                    child: Text(p['name'].toString()),
                  ),
              ],
              onChanged: (v) => setState(() => _promoId = v),
            ),
            const SizedBox(height: JolajuSpacing.x3),
            OutlinedButton.icon(
              onPressed: () async {
                final now = DateTime.now();
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _start,
                  firstDate: DateTime(now.year, now.month, now.day),
                  lastDate: DateTime(now.year + 1),
                );
                if (picked != null) setState(() => _start = picked);
              },
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text('Primeira entrega: ${Formats.date(_start)}'),
            ),
            const SizedBox(height: JolajuSpacing.x4),
            Text(
              '${refills + free} entregas de $interval em $interval dias'
              '${free > 0 ? ' ($free grátis)' : ''} · ${Formats.money(price)} por ciclo',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () =>
              Navigator.of(context)
                  .pop(_SubscribeChoice(_planId, _promoId, _start)),
          child: const Text('Subscrever'),
        ),
      ],
    );
  }
}

class _ExtraDialog extends StatefulWidget {
  const _ExtraDialog({required this.bottles});

  final int bottles;

  @override
  State<_ExtraDialog> createState() => _ExtraDialogState();
}

class _ExtraDialogState extends State<_ExtraDialog> {
  DateTime _date = DateTime.now();
  late final _bottles = TextEditingController(text: '${widget.bottles}');

  @override
  void dispose() {
    _bottles.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Entrega extra'),
      content: SizedBox(
        width: JolajuSizes.dialogSm,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(
              onPressed: () async {
                final now = DateTime.now();
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(now.year, now.month, now.day),
                  lastDate: DateTime(now.year + 1),
                );
                if (picked != null) setState(() => _date = picked);
              },
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text('Dia: ${Formats.date(_date)}'),
            ),
            const SizedBox(height: JolajuSpacing.x3),
            TextField(
              controller: _bottles,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Garrafões'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            final n = int.tryParse(_bottles.text.trim()) ?? 0;
            if (n <= 0) return;
            Navigator.of(context).pop((_date, n));
          },
          child: const Text('Agendar entrega'),
        ),
      ],
    );
  }
}
