import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/api/api_error.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../widgets/item_details.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/jolaju_snackbar.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';
import '../widgets/status_chip.dart';

/// Planos mensais e promoções, geridos pelo gestor (precisa de ligação).
class PlansCard extends StatefulWidget {
  const PlansCard({super.key});

  @override
  State<PlansCard> createState() => _PlansCardState();
}

class _PlansCardState extends State<PlansCard> {
  /// Plano ou promoção aberta nos detalhes: (tipo, id).
  static (String, String)? _opened;

  Widget? _details() {
    final opened = _opened;
    if (opened == null) return null;
    final plan = opened.$1 == 'PLAN';
    final p = (plan ? _plans : _promos)
        .where((x) => '${x['id']}' == opened.$2)
        .firstOrNull;
    if (p == null) return null;
    void back() => setState(() => _opened = null);
    final active = p['active'] != false;
    return ItemDetails(
      inline: true,
      backLabel: plan ? 'Planos' : 'Promoções',
      onBack: back,
      title: p['name']?.toString() ?? '',
      subtitle: plan
          ? '${p['refillsPerCycle']} abastecimentos de ${p['intervalDays']} em '
                '${p['intervalDays']} dias'
          : _promoDates(p),
      status: StatusChip(
        label: active ? 'Ativo' : 'Inativo',
        tone: active ? SemanticTone.success : SemanticTone.neutral,
      ),
      actions: [
        ItemAction(
          label: 'Editar',
          icon: Icons.edit_outlined,
          onPressed: _online ? () => plan ? _editPlan(p) : _editPromo(p) : null,
        ),
        ItemAction(
          label: 'Apagar',
          icon: Icons.delete_outline_rounded,
          destructive: true,
          onPressed: () async {
            await _delete(
              p,
              plan ? 'o plano' : 'a promoção',
              plan
                  ? 'As subscrições já feitas continuam com os valores dele.'
                  : 'Deixa de se aplicar a novas subscrições.',
              (id) => plan
                  ? context.read<AppDependencies>().catalog.deletePlan(id)
                  : context.read<AppDependencies>().catalog.deletePromotion(id),
            );
            final still = (plan ? _plans : _promos).any(
              (x) => x['id'] == p['id'],
            );
            if (mounted && !still) back();
          },
        ),
      ],
      fields: plan
          ? [
              ('Preço', Formats.money((p['price'] as num?)?.toDouble() ?? 0)),
              ('Abastecimentos por ciclo', '${p['refillsPerCycle']}'),
              ('De quantos em quantos dias', '${p['intervalDays']}'),
              ('Garrafões por abastecimento', '${p['bottlesPerRefill']}'),
            ]
          : [('Desconto', _promoValue(p)), ('Datas', _promoDates(p))],
    );
  }

  List<Map<String, dynamic>> _plans = const [];
  List<Map<String, dynamic>> _promos = const [];
  bool _online = false;
  bool _loading = true;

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
    var plans = const <Map<String, dynamic>>[];
    var promos = const <Map<String, dynamic>>[];
    if (online) {
      try {
        plans = await api.listPlans();
        promos = await api.listPromotions();
      } on ApiException {
        // Servidor indisponível.
      }
    }
    if (!mounted) return;
    setState(() {
      _plans = plans;
      _promos = promos;
      _online = online;
      _loading = false;
    });
  }

  Future<void> _save(Future<void> Function() action, String done) async {
    try {
      await action();
      await _load();
      if (!mounted) return;
      showJolajuSnack(context, done);
    } on ApiException catch (e) {
      if (!mounted) return;
      showJolajuSnack(context, e.message, icon: Icons.error_outline_rounded);
    }
  }

  Future<void> _delete(
    Map<String, dynamic> item,
    String what,
    String note,
    Future<void> Function(String id) delete,
  ) async {
    final name = item['name']?.toString() ?? '';
    final ok = await showConfirmDialog(
      context,
      title: 'Apagar $what $name?',
      message: note,
      confirmLabel: 'Apagar',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _save(
      () => delete(item['id'].toString()),
      '${what[0].toUpperCase()}${what.substring(1)} $name foi apagad${what.startsWith('a ') ? 'a' : 'o'}.',
    );
  }

  Future<void> _editPlan([Map<String, dynamic>? plan]) async {
    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _PlanDialog(plan: plan),
    );
    if (body == null || !mounted) return;
    final api = context.read<AppDependencies>().catalog;
    await _save(
      () => api.savePlan(id: plan?['id']?.toString(), body: body),
      'Plano ${body['name']} guardado.',
    );
  }

  Future<void> _editPromo([Map<String, dynamic>? promo]) async {
    final body = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _PromotionDialog(promotion: promo),
    );
    if (body == null || !mounted) return;
    final api = context.read<AppDependencies>().catalog;
    await _save(
      () => api.savePromotion(id: promo?['id']?.toString(), body: body),
      'Promoção ${body['name']} guardada.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: tokens.textMuted);
    const pad = EdgeInsets.symmetric(
      horizontal: JolajuSpacing.x5,
      vertical: JolajuSpacing.x2,
    );

    Widget list(
      List<Map<String, dynamic>> items,
      String empty,
      Widget Function(Map<String, dynamic>) row,
    ) {
      if (_loading) {
        return const Padding(
          padding: EdgeInsets.all(JolajuSpacing.x5),
          child: TableSkeleton(rows: 2, columns: 3),
        );
      }
      if (items.isEmpty) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x4),
          child: Text(
            _online ? empty : 'Disponível quando houver ligação.',
            style: muted,
          ),
        );
      }
      return Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) Divider(height: 1, color: tokens.borderSubtle),
            row(items[i]),
          ],
        ],
      );
    }

    final details = _details();
    if (details != null) return details;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: 'Planos de subscrição',
          subtitle: 'Abastecimentos por ciclo, de quantos em quantos dias',
          trailing: FilledButton.icon(
            onPressed: _online ? () => _editPlan() : null,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Novo plano'),
          ),
          padding: pad,
          child: list(
            _plans,
            'Ainda não há planos.',
            (p) => _Row(
              title: p['name']?.toString() ?? '',
              detail:
                  '${p['refillsPerCycle']} abastecimentos de ${p['intervalDays']} em '
                  '${p['intervalDays']} dias · ${p['bottlesPerRefill']} garrafão(ões) cada',
              active: p['active'] != false,
              value: Formats.money((p['price'] as num?)?.toDouble() ?? 0),
              onOpen: () => setState(() => _opened = ('PLAN', '${p['id']}')),
            ),
          ),
        ),
        const SizedBox(height: JolajuSpacing.x5),
        SectionCard(
          title: 'Promoções e descontos',
          subtitle: 'Aplicadas a quem subscreve dentro das datas',
          trailing: FilledButton.icon(
            onPressed: _online ? () => _editPromo() : null,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Nova promoção'),
          ),
          padding: pad,
          child: list(
            _promos,
            'Ainda não há promoções.',
            (p) => _Row(
              title: p['name']?.toString() ?? '',
              detail: _promoDates(p),
              active: p['active'] != false,
              value: _promoValue(p),
              onOpen: () => setState(() => _opened = ('PROMO', '${p['id']}')),
            ),
          ),
        ),
      ],
    );
  }
}

String _promoValue(Map<String, dynamic> p) {
  final pct = (p['discountPercent'] as num?)?.toDouble() ?? 0;
  final free = (p['freeRefills'] as num?)?.toInt() ?? 0;
  return [
    if (pct > 0) '−${pct.toStringAsFixed(pct % 1 == 0 ? 0 : 1)}%',
    if (free > 0) '+$free grátis',
  ].join(' · ');
}

String _promoDates(Map<String, dynamic> p) {
  final from = DateTime.tryParse(p['startsOn']?.toString() ?? '');
  final to = DateTime.tryParse(p['endsOn']?.toString() ?? '');
  if (from == null && to == null) return 'Sem prazo';
  if (to == null) return 'A partir de ${Formats.date(from)}';
  if (from == null) return 'Até ${Formats.date(to)}';
  return '${Formats.date(from)} a ${Formats.date(to)}';
}

class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    required this.detail,
    required this.active,
    required this.value,
    required this.onOpen,
  });

  final String title;
  final String detail;
  final bool active;
  final String value;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x3),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: tokens.textStrong,
                    ),
                  ),
                  Text(
                    detail,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            StatusChip(
              label: active ? 'Ativo' : 'Inativo',
              tone: active ? SemanticTone.success : SemanticTone.neutral,
            ),
            const SizedBox(width: JolajuSpacing.x4),
            SizedBox(
              width: 140,
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: tokens.textStrong,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final _digits = [FilteringTextInputFormatter.digitsOnly];

int _int(String v) => int.tryParse(v.trim()) ?? 0;

class _PlanDialog extends StatefulWidget {
  const _PlanDialog({this.plan});

  final Map<String, dynamic>? plan;

  @override
  State<_PlanDialog> createState() => _PlanDialogState();
}

class _PlanDialogState extends State<_PlanDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.plan?['name']?.toString() ?? '',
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
    text: ((widget.plan?['price'] as num?)?.toDouble() ?? 0).toStringAsFixed(0),
  );
  late bool _active = widget.plan?['active'] != false;

  @override
  void dispose() {
    for (final c in [_name, _refills, _interval, _bottles, _price]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _positive(String? v) =>
      _int(v ?? '') <= 0 ? 'Indique um número maior que zero.' : null;

  @override
  Widget build(BuildContext context) {
    final refills = _int(_refills.text);
    final interval = _int(_interval.text);
    return AlertDialog(
      title: Text(widget.plan == null ? 'Novo plano' : 'Editar plano'),
      content: SizedBox(
        width: JolajuSizes.dialogSm,
        child: Form(
          key: _formKey,
          onChanged: () => setState(() {}),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Nome do plano'),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Indique o nome.' : null,
              ),
              const SizedBox(height: JolajuSpacing.x3),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _refills,
                      inputFormatters: _digits,
                      decoration: const InputDecoration(
                        labelText: 'Abastecimentos',
                      ),
                      validator: _positive,
                    ),
                  ),
                  const SizedBox(width: JolajuSpacing.x3),
                  Expanded(
                    child: TextFormField(
                      controller: _interval,
                      inputFormatters: _digits,
                      decoration: const InputDecoration(
                        labelText: 'De quantos em quantos dias',
                      ),
                      validator: _positive,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: JolajuSpacing.x3),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _bottles,
                      inputFormatters: _digits,
                      decoration: const InputDecoration(
                        labelText: 'Garrafões por abastecimento',
                      ),
                      validator: _positive,
                    ),
                  ),
                  const SizedBox(width: JolajuSpacing.x3),
                  Expanded(
                    child: TextFormField(
                      controller: _price,
                      inputFormatters: _digits,
                      decoration: const InputDecoration(
                        labelText: 'Preço do ciclo',
                        suffixText: 'AOA',
                      ),
                      validator: _positive,
                    ),
                  ),
                ],
              ),
              if (refills > 0 && interval > 0) ...[
                const SizedBox(height: JolajuSpacing.x3),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Ciclo de ${refills * interval} dias: um abastecimento a '
                    'cada $interval dias.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ativo'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            Navigator.of(context).pop({
              'name': _name.text.trim(),
              'refillsPerCycle': _int(_refills.text),
              'intervalDays': _int(_interval.text),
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

class _PromotionDialog extends StatefulWidget {
  const _PromotionDialog({this.promotion});

  final Map<String, dynamic>? promotion;

  @override
  State<_PromotionDialog> createState() => _PromotionDialogState();
}

class _PromotionDialogState extends State<_PromotionDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.promotion?['name']?.toString() ?? '',
  );
  late final _discount = TextEditingController(
    text: '${(widget.promotion?['discountPercent'] as num?)?.toInt() ?? 0}',
  );
  late final _free = TextEditingController(
    text: '${widget.promotion?['freeRefills'] ?? 0}',
  );
  late DateTime? _from = DateTime.tryParse(
    widget.promotion?['startsOn']?.toString() ?? '',
  );
  late DateTime? _to = DateTime.tryParse(
    widget.promotion?['endsOn']?.toString() ?? '',
  );
  late bool _active = widget.promotion?['active'] != false;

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
    if (picked == null) return;
    setState(() => start ? _from = picked : _to = picked);
  }

  static String? _iso(DateTime? d) => d == null
      ? null
      : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.promotion == null ? 'Nova promoção' : 'Editar promoção',
      ),
      content: SizedBox(
        width: JolajuSizes.dialogSm,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Nome'),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Indique o nome.' : null,
              ),
              const SizedBox(height: JolajuSpacing.x3),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _discount,
                      inputFormatters: _digits,
                      decoration: const InputDecoration(
                        labelText: 'Desconto',
                        suffixText: '%',
                      ),
                      validator: (v) =>
                          _int(v ?? '') > 100 ? 'No máximo 100%.' : null,
                    ),
                  ),
                  const SizedBox(width: JolajuSpacing.x3),
                  Expanded(
                    child: TextFormField(
                      controller: _free,
                      inputFormatters: _digits,
                      decoration: const InputDecoration(
                        labelText: 'Abastecimentos grátis',
                      ),
                      validator: (v) =>
                          _int(_discount.text) == 0 && _int(v ?? '') == 0
                          ? 'Indique um desconto ou abastecimentos grátis.'
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: JolajuSpacing.x3),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pick(true),
                      icon: const Icon(Icons.event_outlined, size: 18),
                      label: Text(
                        _from == null
                            ? 'Início: sempre'
                            : 'Início: ${Formats.date(_from)}',
                      ),
                    ),
                  ),
                  const SizedBox(width: JolajuSpacing.x3),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pick(false),
                      icon: const Icon(Icons.event_outlined, size: 18),
                      label: Text(
                        _to == null
                            ? 'Fim: sem prazo'
                            : 'Fim: ${Formats.date(_to)}',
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
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            if (_from != null && _to != null && _to!.isBefore(_from!)) {
              showJolajuSnack(context, 'O fim é anterior ao início.');
              return;
            }
            Navigator.of(context).pop({
              'name': _name.text.trim(),
              'discountPercent': _int(_discount.text),
              'freeRefills': _int(_free.text),
              'startsOn': _iso(_from),
              'endsOn': _iso(_to),
              'active': _active,
            });
          },
          child: const Text('Guardar promoção'),
        ),
      ],
    );
  }
}
