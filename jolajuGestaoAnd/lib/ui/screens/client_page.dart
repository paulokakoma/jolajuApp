import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/remote/gestao_api.dart';
import '../forms.dart';
import '../labels.dart';
import '../widgets/common.dart';
import 'sms_page.dart';

/// Página do cliente: subscrição, garrafão em seu nome e nova encomenda.
class ClientPage extends StatefulWidget {
  const ClientPage({super.key, required this.client});

  final Json client;

  @override
  State<ClientPage> createState() => _ClientPageState();
}

class _ClientData {
  const _ClientData(this.client, this.subscription, this.bottles);

  final Json client;
  final Json? subscription;
  final List<Json> bottles;
}

class _ClientPageState extends State<ClientPage> {
  bool _busy = false;
  int _revision = 0;

  String get _id => widget.client.str('id');

  Future<_ClientData> _load(GestaoApi api) async {
    final results = await Future.wait([
      api.client(_id),
      api.subscriptions(_id),
      api.bottlesOf('CLIENTE', holderId: _id),
    ]);
    final subs = results[1] as List<Json>;
    Json? active;
    for (final s in subs) {
      if (s.str('status') == 'ATIVA') active = s;
    }
    return _ClientData(results[0] as Json, active, results[2] as List<Json>);
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      // A outbox avisa todas as abas logo após a escrita local.
      if (mounted) notify(context, done);
    } catch (error) {
      if (mounted) notify(context, errorText(error), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _revision++;
        });
      }
    }
  }

  Future<void> _subscribe(String clientName) async {
    final api = context.read<AppServices>().api;
    List<Json> plans;
    List<Json> promos;
    try {
      plans = (await api.plans()).where((p) => p['active'] != false).toList();
      promos = (await api.promotions())
          .where((p) => p['active'] != false)
          .toList();
    } catch (error) {
      if (mounted) notify(context, errorText(error), error: true);
      return;
    }
    if (!mounted) return;
    if (plans.isEmpty) {
      notify(context, 'Crie primeiro um plano em Mais › Planos e promoções.');
      return;
    }
    final choice = await showFormSheet<(String, String?, DateTime)>(
      context,
      _SubscribeForm(clientName: clientName, plans: plans, promotions: promos),
    );
    if (choice == null || !mounted) return;
    await _run(
      () => api.subscribe(
        clientId: _id,
        planId: choice.$1,
        promotionId: choice.$2,
        startsOn: choice.$3,
      ),
      'Subscrição criada; as entregas do ciclo foram planeadas.',
    );
  }

  Future<void> _extra(Json sub) async {
    final result = await showFormSheet<(DateTime, int)>(
      context,
      _ExtraForm(bottles: (sub['bottlesPerRefill'] as num?)?.toInt() ?? 1),
    );
    if (result == null || !mounted) return;
    final api = context.read<AppServices>().api;
    await _run(
      () => api.extraDelivery(sub.str('id'), result.$1, result.$2),
      'Entrega extra agendada para ${Formatters.date(result.$1)}.',
    );
  }

  Future<void> _end(Json sub) async {
    final reason = await askReason(
      context,
      'Terminar a subscrição?',
      'O cliente não renovou: as entregas futuras por fazer são canceladas.',
    );
    if (reason == null || !mounted) return;
    final api = context.read<AppServices>().api;
    await _run(
      () => api.endSubscription(sub.str('id'), reason),
      'Subscrição terminada.',
    );
  }

  Future<void> _edit() async {
    final api = context.read<AppServices>().api;
    final current = await api.client(_id);
    if (!mounted) return;
    final saved = await showFormSheet<bool>(
      context,
      NewClientForm(editing: current),
    );
    if (saved == true && mounted) setState(() => _revision++);
  }

  Future<void> _delete() async {
    final name = widget.client.str('name');
    final ok = await confirmDelete(
      context,
      'Apagar $name?',
      'O cliente deixa de aparecer e a subscrição ativa termina. As '
          'encomendas, entregas e pagamentos dele ficam (pode apagá-los um a um).',
      label: 'Apagar cliente',
    );
    if (!ok || !mounted) return;
    final api = context.read<AppServices>().api;
    final navigator = Navigator.of(context);
    final done = await runAndNotify(
      context,
      () => api.deleteClient(_id),
      '$name apagado.',
    );
    if (done) navigator.pop(true);
  }

  Future<void> _deleteSubscription(Json sub) async {
    final ok = await confirmDelete(
      context,
      'Apagar a subscrição?',
      'A subscrição termina (as entregas futuras são canceladas) e deixa de '
          'aparecer. As entregas já feitas ficam.',
    );
    if (!ok || !mounted) return;
    final api = context.read<AppServices>().api;
    await _run(
      () => api.deleteSubscription(sub.str('id')),
      'Subscrição apagada.',
    );
  }

  Future<void> _assignBottle(Json client) async {
    final done = await proposeFirstBottle(context, client);
    if (done && mounted) setState(() => _revision++);
  }

  Future<void> _rescind(Json client, List<Json> bottles) async {
    final codes = bottles.map((b) => b.str('code')).join(', ');
    final reason = await askReason(
      context,
      'Retirar o garrafão?',
      'Rescisão do contrato: $codes volta ao armazém e o cliente passa a Inativo.',
    );
    if (reason == null || !mounted) return;
    final api = context.read<AppServices>().api;
    await _run(() async {
      for (final b in bottles) {
        await api.adjustBottle(
          bottleId: b.str('id'),
          toState: b.str('physicalState', 'VAZIO'),
          toHolderType: 'ARMAZEM',
          reason: 'Rescisão do contrato: $reason',
        );
      }
      if (client.str('status') != 'INATIVO') {
        await api.changeClientStatus(
          _id,
          'INATIVO',
          reason: 'Rescisão do contrato: $reason',
        );
      }
    }, 'Garrafão retirado.');
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.client.str('name', 'Cliente')),
        actions: [
          IconButton(
            tooltip: 'Enviar SMS',
            onPressed: () => sendSmsToClient(context, widget.client),
            icon: const Icon(Icons.sms_outlined),
          ),
          IconButton(
            tooltip: 'Editar cliente',
            onPressed: _busy ? null : _edit,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Apagar cliente',
            onPressed: _busy ? null : _delete,
            icon: const Icon(Icons.delete_outline, color: AppTheme.danger),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            showFormSheet(context, NewOrderForm(client: widget.client)),
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('Encomenda'),
      ),
      body: AsyncView<_ClientData>(
        key: ValueKey(_revision),
        load: () => _load(api),
        builder: (context, data, reload) {
          final c = data.client;
          final (label, tone) = Labels.client(c.str('status'));
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Panel(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.str('name'),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            '${c.str('code')} · ${c.str('phone')} · Quadra ${c.str('block')}',
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    StatusPill(label, tone: tone),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _subscriptionPanel(c, data.subscription),
              const SizedBox(height: 12),
              _bottlePanel(c, data.bottles),
              if (_busy) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _subscriptionPanel(Json client, Json? sub) {
    const muted = TextStyle(color: AppTheme.textSecondary);
    if (sub == null) {
      return Panel(
        title: 'Subscrição',
        action: FilledButton(
          onPressed: _busy ? null : () => _subscribe(client.str('name')),
          child: const Text('Subscrever'),
        ),
        child: const Text('Sem subscrição ativa.', style: muted),
      );
    }
    final done = (sub['doneInCycle'] as num?)?.toInt() ?? 0;
    final total = (sub['deliveriesInCycle'] as num?)?.toInt() ?? 0;
    final next = DateTime.tryParse(sub.str('nextDelivery'));
    final ends = DateTime.tryParse(sub.str('cycleEndsOn'));
    final promo = sub['promotionName']?.toString();
    return Panel(
      title: 'Subscrição',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${sub.str('planName')} · ${Formatters.money(sub.amount('price'))}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (promo != null) Text('Promoção: $promo', style: muted),
          Text(
            '${sub['refillsPerCycle']} abastecimentos de ${sub['intervalDays']} em '
            '${sub['intervalDays']} dias · ciclo ${sub['cycleNumber']} até ${Formatters.date(ends)}',
            style: muted,
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : done / total,
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$done de $total entregas feitas'
            '${next != null ? ' · próxima a ${Formatters.date(next)}' : ''}',
            style: muted,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _extra(sub),
                icon: const Icon(Icons.add_circle_outline, size: 18),
                label: const Text('Entrega extra'),
              ),
              TextButton(
                onPressed: _busy ? null : () => _end(sub),
                child: const Text('Terminar'),
              ),
              TextButton(
                onPressed: _busy ? null : () => _deleteSubscription(sub),
                style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
                child: const Text('Apagar'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bottlePanel(Json client, List<Json> bottles) {
    return Panel(
      title: 'Garrafão do cliente',
      action: bottles.isEmpty
          ? FilledButton(
              onPressed: _busy ? null : () => _assignBottle(client),
              child: const Text('Atribuir'),
            )
          : TextButton(
              onPressed: _busy ? null : () => _rescind(client, bottles),
              child: const Text('Retirar (rescisão)'),
            ),
      child: bottles.isEmpty
          ? const Text(
              'Ainda não tem garrafão em seu nome; sem garrafão não há entregas.',
              style: TextStyle(color: AppTheme.textSecondary),
            )
          : Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final b in bottles)
                  Chip(
                    avatar: const Icon(Icons.water_drop_outlined, size: 16),
                    label: Text(
                      '${b.str('code')} · ${b.str('physicalState') == 'CHEIO' ? 'cheio' : 'vazio'}',
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Propõe a atribuição do primeiro garrafão ao cliente [client] (com
/// aprovação do gestor). Devolve `true` se ficou atribuído.
Future<bool> proposeFirstBottle(BuildContext context, Json client) async {
  final api = context.read<AppServices>().api;
  final id = client.str('id');
  try {
    if ((await api.bottlesOf('CLIENTE', holderId: id)).isNotEmpty) return false;
    final stock = await api.bottlesOf('ARMAZEM', size: 100);
    final next = stock
        .where((b) => b.str('physicalState') == 'CHEIO')
        .firstOrNull;
    if (!context.mounted) return false;
    if (next == null) {
      notify(context, 'Não há garrafões cheios no armazém.', error: true);
      return false;
    }
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Atribuir o primeiro garrafão?'),
        content: Text(
          'O garrafão ${next.str('code')} fica em nome de ${client.str('name')} '
          'e o cliente passa a Ativo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Mais tarde'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Aprovar'),
          ),
        ],
      ),
    );
    if (approved != true || !context.mounted) return false;
    await api.adjustBottle(
      bottleId: next.str('id'),
      toState: 'CHEIO',
      toHolderType: 'CLIENTE',
      toHolderId: id,
      reason: 'Primeiro garrafão (aprovado pela gestão)',
    );
    if (client.str('status') != 'ATIVO') {
      await api.changeClientStatus(id, 'ATIVO');
    }
    if (context.mounted) {
      notify(context, '${next.str('code')} atribuído a ${client.str('name')}.');
    }
    return true;
  } catch (error) {
    if (context.mounted) notify(context, errorText(error), error: true);
    return false;
  }
}

class _SubscribeForm extends StatefulWidget {
  const _SubscribeForm({
    required this.clientName,
    required this.plans,
    required this.promotions,
  });

  final String clientName;
  final List<Json> plans;
  final List<Json> promotions;

  @override
  State<_SubscribeForm> createState() => _SubscribeFormState();
}

class _SubscribeFormState extends State<_SubscribeForm> {
  // Por omissão: Plano Normal (6 000 Kz, de 5 em 5 dias), se existir.
  late String _planId = widget.plans
      .firstWhere(
        (p) => p.str('id') == '00000000-0000-4000-9000-000000000001',
        orElse: () => widget.plans.first,
      )
      .str('id');
  String? _promoId;
  DateTime _start = DateTime.now();

  bool _valid(Json p) {
    final day = DateTime(_start.year, _start.month, _start.day);
    final from = DateTime.tryParse(p.str('startsOn'));
    final to = DateTime.tryParse(p.str('endsOn'));
    return (from == null || !day.isBefore(from)) &&
        (to == null || !day.isAfter(to));
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plans.firstWhere((p) => p.str('id') == _planId);
    final promos = widget.promotions.where(_valid).toList();
    if (_promoId != null && !promos.any((p) => p.str('id') == _promoId))
      _promoId = null;
    final promo = promos.where((p) => p.str('id') == _promoId).firstOrNull;
    final pct = promo?.amount('discountPercent') ?? 0;
    final free = (promo?['freeRefills'] as num?)?.toInt() ?? 0;
    final refills = (plan['refillsPerCycle'] as num?)?.toInt() ?? 0;
    final interval = (plan['intervalDays'] as num?)?.toInt() ?? 0;
    final price = plan.amount('price') * (100 - pct) / 100;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Subscrição de ${widget.clientName}',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: _planId,
          decoration: const InputDecoration(labelText: 'Plano'),
          items: [
            for (final p in widget.plans)
              DropdownMenuItem(value: p.str('id'), child: Text(p.str('name'))),
          ],
          onChanged: (v) => setState(() => _planId = v ?? _planId),
        ),
        const SizedBox(height: 12),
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
                value: p.str('id'),
                child: Text(p.str('name')),
              ),
          ],
          onChanged: (v) => setState(() => _promoId = v),
        ),
        const SizedBox(height: 12),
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
          label: Text('Primeira entrega: ${Formatters.date(_start)}'),
        ),
        const SizedBox(height: 12),
        Text(
          '${refills + free} entregas de $interval em $interval dias'
          '${free > 0 ? ' ($free grátis)' : ''} · ${Formatters.money(price)} por ciclo',
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.pop(context, (_planId, _promoId, _start)),
          child: const Text('Subscrever'),
        ),
      ],
    );
  }
}

class _ExtraForm extends StatefulWidget {
  const _ExtraForm({required this.bottles});

  final int bottles;

  @override
  State<_ExtraForm> createState() => _ExtraFormState();
}

class _ExtraFormState extends State<_ExtraForm> {
  DateTime _date = DateTime.now();
  late final _bottles = TextEditingController(text: '${widget.bottles}');

  @override
  void dispose() {
    _bottles.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Entrega extra',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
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
          label: Text('Dia: ${Formatters.date(_date)}'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _bottles,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: 'Garrafões'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () {
            final n = int.tryParse(_bottles.text.trim()) ?? 0;
            if (n > 0) Navigator.pop(context, (_date, n));
          },
          child: const Text('Agendar entrega'),
        ),
      ],
    );
  }
}
