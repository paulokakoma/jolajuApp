import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../core/api/api_error.dart';
import '../../core/auth/session_controller.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/remote/gestao_api.dart';
import '../../data/sync/outbox_sync.dart';
import '../forms.dart';
import '../labels.dart';
import '../delivery_details.dart';
import '../widgets/details_page.dart';
import '../widgets/paged.dart';
import '../widgets/common.dart';
import 'couriers_page.dart';
import 'plans_page.dart';
import 'reports_page.dart';
import 'settings_page.dart';
import 'sms_page.dart';

class MoreTab extends StatelessWidget {
  const MoreTab({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final sync = context.watch<OutboxSync>();
    final user = session.user;

    void open(String title, Widget body) => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: body,
        ),
      ),
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Panel(
          child: Row(
            children: [
              CircleAvatar(radius: 24, child: Text(user?.initials ?? '?')),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user?.fullName ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      user?.roleLabel ?? '',
                      style: const TextStyle(color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: const Text('Encomendas'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open('Encomendas', const _OrdersView()),
              ),
              ListTile(
                leading: const Icon(Icons.groups_outlined),
                title: const Text('Equipa'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open('Equipa', const CouriersPage()),
              ),
              ListTile(
                leading: const Icon(Icons.insights_outlined),
                title: const Text('Relatórios'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open('Relatórios', const ReportsPage()),
              ),
              ListTile(
                leading: const Icon(Icons.sms_outlined),
                title: const Text('Mensagens SMS'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open('Mensagens SMS', const SmsPage()),
              ),
              ListTile(
                leading: const Icon(Icons.sell_outlined),
                title: const Text('Preços da venda rápida'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    open('Preços da venda rápida', const _QuickPricesView()),
              ),
              ListTile(
                leading: const Icon(Icons.event_repeat),
                title: const Text('Planos e promoções'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open('Planos e promoções', const PlansPage()),
              ),
              ListTile(
                leading: const Icon(Icons.category_outlined),
                title: const Text('Categorias financeiras'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    open('Categorias financeiras', const CategoriesPage()),
              ),
              ListTile(
                leading: const Icon(Icons.water_drop_outlined),
                title: const Text('Garrafões'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open('Garrafões', const _BottlesView()),
              ),
              ListTile(
                leading: const Icon(Icons.sync_rounded),
                title: const Text('Sincronização'),
                subtitle: Text(
                  sync.pending == 0
                      ? (sync.lastSyncAt == null
                            ? 'Sem alterações por enviar'
                            : 'Tudo enviado · ${Formatters.time(sync.lastSyncAt)}')
                      : '${sync.pending} alteração(ões) por enviar',
                ),
                trailing: sync.problems > 0
                    ? StatusPill(
                        '${sync.problems} recusada(s)',
                        tone: Tone.danger,
                      )
                    : null,
                onTap: () => sync.sync(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Panel(
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.lock_reset_outlined),
            title: const Text('Mudar palavra-passe'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => changeManagerPassword(context),
          ),
        ),
        const SizedBox(height: 12),
        Panel(
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.logout, color: AppTheme.danger),
            title: const Text(
              'Terminar sessão',
              style: TextStyle(color: AppTheme.danger),
            ),
            onTap: () async {
              if (sync.pending > 0) {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Há alterações por enviar'),
                    content: Text(
                      '${sync.pending} alteração(ões) ainda não chegaram ao servidor. '
                      'Ficam guardadas e são enviadas no próximo login.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Voltar'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Sair'),
                      ),
                    ],
                  ),
                );
                if (ok != true) return;
              }
              await session.logout();
            },
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Versão ${AppConfig.appVersion} · ${AppConfig.apiBaseUrl}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
        ),
      ],
    );
  }
}

class _OrdersView extends StatelessWidget {
  const _OrdersView();

  /// Encomendas feitas e, de cada cliente, só a próxima por entregar (a
  /// seguinte aparece quando esta for entregue ou cancelada). Por fazer
  /// primeiro, da mais antiga para a mais recente.
  static Future<(List<Json>, Map<String, Json>)> _load(GestaoApi api) async {
    final byOrder = {
      for (final d in await api.deliveries()) d.str('orderId'): d,
    };
    final next = {for (final d in await api.nextDeliveries()) d.str('id')};
    final orders = await api.orders();
    bool openOrder(Json o) =>
        !const {'CONCLUIDA', 'CANCELADA'}.contains(o.str('status'));
    final shown = [
      for (final o in orders)
        if (!openOrder(o) || next.contains(byOrder[o.str('id')]?.str('id'))) o,
    ];
    DateTime day(Json o) =>
        GestaoApi.dayOf(byOrder[o.str('id')] ?? const {}) ??
        o.date('createdAt') ??
        DateTime(0);
    shown.sort((a, b) {
      final oa = openOrder(a) ? 0 : 1, ob = openOrder(b) ? 0 : 1;
      if (oa != ob) return oa - ob;
      return oa == 0 ? day(a).compareTo(day(b)) : day(b).compareTo(day(a));
    });
    return (shown, byOrder);
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showFormSheet(context, const NewOrderForm()),
        icon: const Icon(Icons.add),
        label: const Text('Encomenda'),
      ),
      body: AsyncView<(List<Json>, Map<String, Json>)>(
        load: () => _load(api),
        builder: (context, data, reload) {
          final (list, byOrder) = data;
          if (list.isEmpty) {
            return ListView(
              children: const [
                MessageView(
                  icon: Icons.receipt_long,
                  title: 'Ainda não há encomendas',
                ),
              ],
            );
          }
          return PagedList<Json>(
            items: list,
            divided: true,
            itemBuilder: (context, o) {
              final d = byOrder[o.str('id')];
              final (label, tone, icon) = d == null
                  ? (
                      Labels.order(o.str('status')).$1,
                      Labels.order(o.str('status')).$2,
                      Icons.receipt_long,
                    )
                  : Labels.deliveryState(d);
              final late = d != null && Labels.lateDays(d) > 0;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  o.str('clientName').isEmpty
                      ? o.str('code')
                      : o.str('clientName'),
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  d == null
                      ? Formatters.money(o.amount('totalAmount'))
                      : '${Labels.when(d)} · ${Formatters.money(o.amount('totalAmount'))}',
                  style: late
                      ? const TextStyle(
                          color: AppTheme.danger,
                          fontWeight: FontWeight.w700,
                        )
                      : null,
                ),
                trailing: StatusPill(label, tone: tone, icon: icon),
                onTap: () => _orderDetails(context, o, d),
              );
            },
          );
        },
      ),
    );
  }
}

/// Detalhes da encomenda com todas as ações (inativas quando não se
/// aplicam).
Future<void> _orderDetails(BuildContext context, Json order, Json? d) {
  final items = [
    for (final it in (order['items'] as List? ?? const []))
      if (it is Map) '${it['quantity']}× ${it['description']}',
  ].join(', ');
  final open = d != null && GestaoApi.isOpen(d);
  return openDetails(
    context,
    title: order.str('clientName').isEmpty
        ? order.str('code')
        : order.str('clientName'),
    subtitle: order.str('code'),
    status: d == null ? null : Labels.deliveryState(d),
    actions: [
      DetailAction(
        'Fazer entrega',
        Icons.local_shipping_outlined,
        primary: true,
        onPressed: open ? () => markDelivered(context, d) : null,
      ),
      DetailAction(
        'Remarcar',
        Icons.event_repeat,
        onPressed: open
            ? () async {
                await rescheduleDelivery(context, d);
                return true;
              }
            : null,
      ),
      DetailAction(
        'Editar',
        Icons.edit_outlined,
        onPressed: () async {
          await editOrder(context, order.str('id'));
          return true;
        },
      ),
      DetailAction(
        'Apagar',
        Icons.delete_outline,
        destructive: true,
        onPressed: () => deleteOrder(
          context,
          orderId: order.str('id'),
          code: order.str('code'),
        ),
      ),
    ],
    fields: [
      ('Encomenda', items),
      ('Total', Formatters.money(order.amount('totalAmount'))),
      if (d != null) ('Entrega', Labels.when(d)),
      if (d != null)
        (
          'Entregador',
          d.str('courierName').isEmpty
              ? 'Sem entregador'
              : d.str('courierName'),
        ),
      ('Criada em', Formatters.dateTime(order.date('createdAt'))),
    ],
  );
}

class _BottlesView extends StatefulWidget {
  const _BottlesView();

  @override
  State<_BottlesView> createState() => _BottlesViewState();
}

/// Garrafões: só os totais que importam (total, no armazém, com clientes,
/// vendidos, danificados) e a lista, 10 por página. Tocar abre os detalhes
/// (Editar, Apagar); "Selecionar" apaga vários; "Apagar todos" limpa tudo.
/// Depois de apagar, os que ficam voltam a ser numerados sem buracos.
class _BottlesViewState extends State<_BottlesView> {
  static const _conditions = {
    'BOM': 'Bom',
    'DANIFICADO': 'Danificado',
    'INUTILIZAVEL': 'Inutilizável',
  };

  bool _selecting = false;
  Set<String> _selected = {};
  int _filter = 0; // 0 todos, 1 armazém, 2 clientes, 3 danificados
  int _key = 0;

  GestaoApi get _api => context.read<AppServices>().api;

  static bool _damaged(Json b) =>
      b.str('physicalState') == 'DANIFICADO' ||
      const {'DANIFICADO', 'INUTILIZAVEL'}.contains(b.str('condition'));

  Future<(List<Json>, Set<String>)> _load() async {
    final bottles = await _api.allBottles();
    // Vendidos: estão com um cliente sem plano (comprou o garrafão).
    final sold = {
      for (final c in await _api.local.all(GestaoApi.client_))
        if (const {'ANONIMO', 'INDEPENDENTE'}.contains(c.str('customerType')))
          c.str('id'),
    };
    return (bottles, sold);
  }

  void _reload() => setState(() {
    _key++;
    _selected = {};
    _selecting = false;
  });

  Future<void> _removeAll(List<Json> gone) async {
    for (final b in gone) {
      await _api.deleteBottle(b.str('id'));
    }
    final ids = {for (final b in gone) b.str('id')};
    final left = [
      for (final b in await _api.allBottles())
        if (!ids.contains(b.str('id'))) b,
    ];
    int? number(Json b) {
      final code = b.str('code').toUpperCase();
      return code.startsWith('GAR-') ? int.tryParse(code.substring(4)) : null;
    }

    // Por ordem crescente: o código de destino está sempre livre.
    final numbered = [
      for (final b in left)
        if (number(b) != null) b,
    ]..sort((a, b) => number(a)!.compareTo(number(b)!));
    for (var i = 0; i < numbered.length; i++) {
      final b = numbered[i];
      if (number(b) == i + 1) continue;
      await _api.updateBottle(
        b.str('id'),
        code: 'GAR-${'${i + 1}'.padLeft(6, '0')}',
        condition: b.str('condition', 'BOM'),
      );
    }
    if (mounted) _reload();
  }

  Future<void> _deleteSome(List<Json> gone, String title) async {
    final ok = await confirmDelete(
      context,
      title,
      'Saem do stock. Os que ficam voltam a ser numerados sem buracos '
      '(GAR-000001, 2, 3…).',
    );
    if (!ok || !mounted) return;
    await runAndNotify(
      context,
      () => _removeAll(gone),
      gone.length == 1
          ? '1 garrafão apagado.'
          : '${gone.length} garrafões apagados.',
    );
  }

  Future<bool> _edit(Json b) async {
    final api = _api;
    final code = b.str('code');
    final codeCtrl = TextEditingController(text: code);
    var condition = _conditions.containsKey(b.str('condition'))
        ? b.str('condition')
        : 'BOM';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('Editar $code'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: codeCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(labelText: 'Código'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: condition,
                decoration: const InputDecoration(labelText: 'Condição'),
                items: [
                  for (final e in _conditions.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => setState(() => condition = v ?? condition),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    final newCode = codeCtrl.text.trim();
    if (ok != true || newCode.isEmpty || !mounted) return false;
    return runAndNotify(
      context,
      () => api.updateBottle(b.str('id'), code: newCode, condition: condition),
      'Garrafão ${newCode.toUpperCase()} guardado.',
    );
  }

  void _details(Json b, Set<String> sold) {
    openDetails(
      context,
      title: b.str('code'),
      status: _damaged(b)
          ? ('Danificado', Tone.danger, Icons.report_outlined)
          : ('Bom', Tone.success, Icons.check_circle_outline),
      actions: [
        DetailAction('Editar', Icons.edit_outlined, onPressed: () => _edit(b)),
        DetailAction(
          'Apagar',
          Icons.delete_outline,
          destructive: true,
          onPressed: () async {
            await _deleteSome([b], 'Apagar o garrafão ${b.str('code')}?');
            return true;
          },
        ),
      ],
      fields: [
        ('Onde está', _where(b, sold)),
        ('Condição', _conditions[b.str('condition')] ?? b.str('condition')),
        if (b.str('lastClientName').isNotEmpty)
          ('Último cliente', b.str('lastClientName')),
      ],
    );
  }

  static String _where(Json b, Set<String> sold) => switch (b.str(
    'holderType',
  )) {
    'ARMAZEM' => 'Armazém',
    'CLIENTE' => sold.contains(b.str('holderId')) ? 'Vendido' : 'Com cliente',
    'ENTREGADOR' => 'Com o entregador',
    final o => o,
  };

  @override
  Widget build(BuildContext context) {
    return AsyncView<(List<Json>, Set<String>)>(
      key: ValueKey(_key),
      load: _load,
      builder: (context, data, reload) {
        final (bottles, sold) = data;
        bool atClient(Json b) =>
            b.str('holderType') == 'CLIENTE' &&
            !sold.contains(b.str('holderId'));
        bool isSold(Json b) =>
            b.str('holderType') == 'CLIENTE' &&
            sold.contains(b.str('holderId'));
        bool inStore(Json b) =>
            b.str('holderType') == 'ARMAZEM' && !_damaged(b);
        final shown = switch (_filter) {
          1 => bottles.where(inStore).toList(),
          2 => bottles.where(atClient).toList(),
          3 => bottles.where(_damaged).toList(),
          _ => bottles,
        };
        Widget kpi(String label, int value, int filter) => Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: filter < 0 ? null : () => setState(() => _filter = filter),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  Text(
                    '$value',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: _filter == filter ? AppTheme.primaryBright : null,
                    ),
                  ),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        return PagedList<Json>(
          items: shown,
          divided: true,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          header: [
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
              child: Column(
                children: [
                  Row(
                    children: [
                      kpi('Total geral', bottles.length, 0),
                      kpi('No armazém', bottles.where(inStore).length, 1),
                      kpi('Com clientes', bottles.where(atClient).length, 2),
                    ],
                  ),
                  Row(
                    children: [
                      kpi('Vendidos', bottles.where(isSold).length, -1),
                      kpi('Danificados', bottles.where(_damaged).length, 3),
                      const Expanded(child: SizedBox()),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => _stockEntry(context, () async => _reload()),
              icon: const Icon(Icons.add),
              label: const Text('Dar entrada de garrafões'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: bottles.isEmpty
                        ? null
                        : () => setState(() {
                            _selecting = !_selecting;
                            _selected = {};
                          }),
                    child: Text(_selecting ? 'Concluído' : 'Selecionar'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.danger,
                    ),
                    onPressed: _selecting
                        ? (_selected.isEmpty
                              ? null
                              : () => _deleteSome([
                                  for (final b in bottles)
                                    if (_selected.contains(b.str('id'))) b,
                                ], 'Apagar ${_selected.length} garrafão(ões)?'))
                        : (bottles.isEmpty
                              ? null
                              : () => _deleteSome(
                                  bottles,
                                  'Apagar todos os ${bottles.length} garrafões?',
                                )),
                    child: Text(
                      _selecting
                          ? 'Apagar ${_selected.length}'
                          : 'Apagar todos',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (shown.isEmpty)
              const MessageView(
                icon: Icons.water_drop_outlined,
                title: 'Sem garrafões aqui',
              ),
          ],
          itemBuilder: (context, b) => ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: _selecting
                ? Checkbox(
                    value: _selected.contains(b.str('id')),
                    onChanged: (v) => setState(() {
                      v == true
                          ? _selected.add(b.str('id'))
                          : _selected.remove(b.str('id'));
                    }),
                  )
                : const Icon(Icons.water_drop_outlined),
            title: Text(b.str('code')),
            subtitle: Text(_where(b, sold)),
            trailing: _damaged(b)
                ? const StatusPill('Danificado', tone: Tone.danger)
                : null,
            onTap: _selecting
                ? () => setState(() {
                    _selected.contains(b.str('id'))
                        ? _selected.remove(b.str('id'))
                        : _selected.add(b.str('id'));
                  })
                : () => _details(b, sold),
          ),
        );
      },
    );
  }
}

/// Entrada de garrafões novos no armazém (cheios): o gestor indica a
/// quantidade e o servidor gera os códigos GAR-, que se mostram para colar
/// as etiquetas.
Future<void> _stockEntry(
  BuildContext context,
  Future<void> Function() reload,
) async {
  final api = context.read<AppServices>().api;
  final qty = TextEditingController(text: '1');
  final quantity = await showDialog<int>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Dar entrada de garrafões'),
      content: TextField(
        controller: qty,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'Quantidade',
          helperText: 'Entram cheios no armazém.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            final n = int.tryParse(qty.text.trim()) ?? 0;
            if (n >= 1 && n <= 500) Navigator.of(dialogContext).pop(n);
          },
          child: const Text('Dar entrada'),
        ),
      ],
    ),
  );
  qty.dispose();
  if (quantity == null || !context.mounted) return;
  final List<String> codes;
  try {
    codes = await api.bottleStockEntry(quantity);
  } on ApiException catch (e) {
    if (context.mounted) {
      notify(
        context,
        e.isNetworkError ? 'Sem ligação à internet' : e.message,
        error: true,
      );
    }
    return;
  }
  await reload();
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('${codes.length} garrafão(ões) no armazém'),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView(
          shrinkWrap: true,
          children: [
            const Text(
              'Cole uma etiqueta com o código em cada garrafão:',
              style: TextStyle(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 8),
            for (final c in codes)
              SelectableText(
                c,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Fechar'),
        ),
      ],
    ),
  );
}

/// A gestão edita os preços da venda rápida (5 L, 6 L, 10 L e 20 L).
class _QuickPricesView extends StatefulWidget {
  const _QuickPricesView();

  @override
  State<_QuickPricesView> createState() => _QuickPricesViewState();
}

class _QuickPricesViewState extends State<_QuickPricesView> {
  final _fields = {
    for (final (id, _, _) in GestaoApi.quickProducts)
      id: TextEditingController(),
  };

  @override
  void initState() {
    super.initState();
    context.read<AppServices>().api.quickPrices().then((prices) {
      if (!mounted) return;
      for (final e in prices.entries) {
        _fields[e.key]?.text = e.value.toStringAsFixed(0);
      }
    });
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final api = context.read<AppServices>().api;
    final prices = <String, double>{};
    for (final (id, _, _) in GestaoApi.quickProducts) {
      final v = double.tryParse(_fields[id]!.text.trim().replaceAll(',', '.'));
      if (v == null || v <= 0) {
        notify(context, 'Indique preços maiores que zero.', error: true);
        return;
      }
      prices[id] = v;
    }
    final current = await api.quickPrices();
    for (final (id, label, _) in GestaoApi.quickProducts) {
      if (current[id] != prices[id])
        await api.saveQuickPrice(id, label, prices[id]!);
    }
    if (mounted) notify(context, 'Preços guardados.');
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final (id, label, _) in GestaoApi.quickProducts) ...[
          TextField(
            controller: _fields[id],
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Preço $label',
              suffixText: 'Kz',
            ),
          ),
          const SizedBox(height: 12),
        ],
        FilledButton(onPressed: _save, child: const Text('Guardar preços')),
      ],
    );
  }
}
