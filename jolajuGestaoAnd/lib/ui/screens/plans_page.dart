import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/remote/gestao_api.dart';
import '../forms.dart';
import '../widgets/common.dart';

/// Planos de subscrição e promoções, criados pelo gestor.
class PlansPage extends StatefulWidget {
  const PlansPage({super.key});

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage> {
  int _revision = 0;

  Future<(List<Json>, List<Json>)> _load(GestaoApi api) async {
    final r = await Future.wait([api.plans(), api.promotions()]);
    return (r[0], r[1]);
  }

  Future<void> _save(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) notify(context, done);
    } catch (error) {
      if (mounted) notify(context, errorText(error), error: true);
    }
    if (mounted) setState(() => _revision++);
  }

  Future<void> _editPlan([Json? plan]) async {
    final body = await showFormSheet<Json>(context, _PlanForm(plan: plan));
    if (body == null || !mounted) return;
    final api = context.read<AppServices>().api;
    await _save(
      () => api.savePlan(plan?.str('id'), body),
      'Plano ${body['name']} guardado.',
    );
  }

  Future<void> _editPromo([Json? promo]) async {
    final body = await showFormSheet<Json>(
      context,
      _PromotionForm(promotion: promo),
    );
    if (body == null || !mounted) return;
    final api = context.read<AppServices>().api;
    await _save(
      () => api.savePromotion(promo?.str('id'), body),
      'Promoção ${body['name']} guardada.',
    );
  }

  Future<void> _delete(Json item, {required bool plan}) async {
    final name = item.str('name');
    final ok = await confirmDelete(
      context,
      plan ? 'Apagar o plano $name?' : 'Apagar a promoção $name?',
      plan
          ? 'As subscrições já feitas continuam com os valores dele.'
          : 'Deixa de se aplicar a novas subscrições.',
    );
    if (!ok || !mounted) return;
    final api = context.read<AppServices>().api;
    await _save(
      () => plan
          ? api.deletePlan(item.str('id'))
          : api.deletePromotion(item.str('id')),
      plan ? 'Plano $name apagado.' : 'Promoção $name apagada.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    return AsyncView<(List<Json>, List<Json>)>(
      key: ValueKey(_revision),
      load: () => _load(api),
      builder: (context, data, reload) {
        final (plans, promos) = data;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Panel(
              title: 'Planos',
              action: TextButton.icon(
                onPressed: () => _editPlan(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Novo'),
              ),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: plans.isEmpty
                  ? const MessageView(
                      icon: Icons.event_repeat,
                      title: 'Ainda não há planos',
                    )
                  : Column(
                      children: [
                        for (final p in plans)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(p.str('name')),
                            subtitle: Text(
                              '${p['refillsPerCycle']} abastecimentos de ${p['intervalDays']} em '
                              '${p['intervalDays']} dias${p['active'] == false ? ' · inativo' : ''}',
                            ),
                            trailing: _Trailing(
                              Formatters.money(p.amount('price')),
                              onDelete: () => _delete(p, plan: true),
                            ),
                            onTap: () => _editPlan(p),
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            Panel(
              title: 'Promoções e descontos',
              action: TextButton.icon(
                onPressed: () => _editPromo(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Nova'),
              ),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: promos.isEmpty
                  ? const MessageView(
                      icon: Icons.local_offer_outlined,
                      title: 'Ainda não há promoções',
                    )
                  : Column(
                      children: [
                        for (final p in promos)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(p.str('name')),
                            subtitle: Text(
                              '${_dates(p)}${p['active'] == false ? ' · inativa' : ''}',
                            ),
                            trailing: _Trailing(
                              _value(p),
                              onDelete: () => _delete(p, plan: false),
                            ),
                            onTap: () => _editPromo(p),
                          ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

String _value(Json p) {
  final pct = p.amount('discountPercent');
  final free = (p['freeRefills'] as num?)?.toInt() ?? 0;
  return [
    if (pct > 0) '−${pct.toStringAsFixed(0)}%',
    if (free > 0) '+$free grátis',
  ].join(' · ');
}

String _dates(Json p) {
  final from = DateTime.tryParse(p.str('startsOn'));
  final to = DateTime.tryParse(p.str('endsOn'));
  if (from == null && to == null) return 'Sem prazo';
  if (to == null) return 'A partir de ${Formatters.date(from)}';
  if (from == null) return 'Até ${Formatters.date(to)}';
  return '${Formatters.date(from)} a ${Formatters.date(to)}';
}

final _digits = [FilteringTextInputFormatter.digitsOnly];
int _int(String v) => int.tryParse(v.trim()) ?? 0;

class _Trailing extends StatelessWidget {
  const _Trailing(this.value, {required this.onDelete});

  final String value;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        IconButton(
          tooltip: 'Apagar',
          onPressed: onDelete,
          icon: const Icon(Icons.delete_outline, color: AppTheme.danger),
        ),
      ],
    );
  }
}

class _PlanForm extends StatefulWidget {
  const _PlanForm({this.plan});

  final Json? plan;

  @override
  State<_PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends State<_PlanForm> {
  late final _name = TextEditingController(
    text: widget.plan?.str('name') ?? '',
  );
  late final _refills = TextEditingController(
    text: '${widget.plan?['refillsPerCycle'] ?? 6}',
  );
  late final _interval = TextEditingController(
    text: '${widget.plan?['intervalDays'] ?? 5}',
  );
  late final _bottles = TextEditingController(
    text: '${widget.plan?['bottlesPerRefill'] ?? 1}',
  );
  late final _price = TextEditingController(
    text: (widget.plan?.amount('price') ?? 0).toStringAsFixed(0),
  );
  late bool _active = widget.plan?['active'] != false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _refills, _interval, _bottles, _price]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _number(TextEditingController c, String label, {String? suffix}) =>
      TextField(
        controller: c,
        keyboardType: TextInputType.number,
        inputFormatters: _digits,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: label, suffixText: suffix),
      );

  @override
  Widget build(BuildContext context) {
    final refills = _int(_refills.text);
    final interval = _int(_interval.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.plan == null ? 'Novo plano' : 'Editar plano',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Nome do plano'),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _number(_refills, 'Abastecimentos')),
            const SizedBox(width: 12),
            Expanded(child: _number(_interval, 'De X em X dias')),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _number(_bottles, 'Garrafões cada')),
            const SizedBox(width: 12),
            Expanded(child: _number(_price, 'Preço do ciclo', suffix: 'AOA')),
          ],
        ),
        if (refills > 0 && interval > 0) ...[
          const SizedBox(height: 8),
          Text(
            'Ciclo de ${refills * interval} dias: um abastecimento a cada $interval dias.',
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Ativo'),
          value: _active,
          onChanged: (v) => setState(() => _active = v),
        ),
        if (_error != null)
          Text(_error!, style: const TextStyle(color: AppTheme.danger)),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () {
            if (_name.text.trim().isEmpty ||
                refills <= 0 ||
                interval <= 0 ||
                _int(_bottles.text) <= 0 ||
                _int(_price.text) <= 0) {
              setState(
                () => _error = 'Preencha o nome e números maiores que zero.',
              );
              return;
            }
            Navigator.pop(context, <String, dynamic>{
              'name': _name.text.trim(),
              'refillsPerCycle': refills,
              'intervalDays': interval,
              'bottlesPerRefill': _int(_bottles.text),
              'price': _int(_price.text),
              'active': _active,
            });
          },
          child: const Text('Guardar plano'),
        ),
      ],
    );
  }
}

class _PromotionForm extends StatefulWidget {
  const _PromotionForm({this.promotion});

  final Json? promotion;

  @override
  State<_PromotionForm> createState() => _PromotionFormState();
}

class _PromotionFormState extends State<_PromotionForm> {
  late final _name = TextEditingController(
    text: widget.promotion?.str('name') ?? '',
  );
  late final _discount = TextEditingController(
    text: (widget.promotion?.amount('discountPercent') ?? 0).toStringAsFixed(0),
  );
  late final _free = TextEditingController(
    text: '${widget.promotion?['freeRefills'] ?? 0}',
  );
  late DateTime? _from = DateTime.tryParse(
    widget.promotion?.str('startsOn') ?? '',
  );
  late DateTime? _to = DateTime.tryParse(widget.promotion?.str('endsOn') ?? '');
  late bool _active = widget.promotion?['active'] != false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _discount.dispose();
    _free.dispose();
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: (start ? _from : _to) ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked != null) setState(() => start ? _from = picked : _to = picked);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.promotion == null ? 'Nova promoção' : 'Editar promoção',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Nome'),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _discount,
                keyboardType: TextInputType.number,
                inputFormatters: _digits,
                decoration: const InputDecoration(
                  labelText: 'Desconto',
                  suffixText: '%',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _free,
                keyboardType: TextInputType.number,
                inputFormatters: _digits,
                decoration: const InputDecoration(labelText: 'Grátis'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _pick(true),
                child: Text(
                  _from == null
                      ? 'Início: sempre'
                      : 'Início ${Formatters.date(_from)}',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _pick(false),
                child: Text(
                  _to == null
                      ? 'Fim: sem prazo'
                      : 'Fim ${Formatters.date(_to)}',
                ),
              ),
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Ativa'),
          value: _active,
          onChanged: (v) => setState(() => _active = v),
        ),
        if (_error != null)
          Text(_error!, style: const TextStyle(color: AppTheme.danger)),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () {
            final pct = _int(_discount.text);
            final free = _int(_free.text);
            String? error;
            if (_name.text.trim().isEmpty) {
              error = 'Indique o nome.';
            } else if (pct > 100) {
              error = 'O desconto é no máximo 100%.';
            } else if (pct == 0 && free == 0) {
              error = 'Indique um desconto ou abastecimentos grátis.';
            } else if (_from != null && _to != null && _to!.isBefore(_from!)) {
              error = 'O fim é anterior ao início.';
            }
            if (error != null) {
              setState(() => _error = error);
              return;
            }
            Navigator.pop(context, <String, dynamic>{
              'name': _name.text.trim(),
              'discountPercent': pct,
              'freeRefills': free,
              'startsOn': _from == null ? null : GestaoApi.isoDay(_from!),
              'endsOn': _to == null ? null : GestaoApi.isoDay(_to!),
              'active': _active,
            });
          },
          child: const Text('Guardar promoção'),
        ),
      ],
    );
  }
}
