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

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showFormSheet(context, const NewOrderForm()),
        icon: const Icon(Icons.add),
        label: const Text('Encomenda'),
      ),
      body: AsyncView<List<Json>>(
        load: api.orders,
        builder: (context, list, reload) {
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
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: list.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final o = list[i];
              final (label, tone) = Labels.order(o.str('status'));
              final items = [
                for (final it in (o['items'] as List? ?? const []))
                  if (it is Map) '${it['quantity']}× ${it['description']}',
              ].join(', ');
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${o.str('code')} · ${Formatters.money(o.amount('totalAmount'))}',
                ),
                subtitle: Text(
                  '$items\n${Formatters.dateTime(o.date('createdAt'))}',
                ),
                isThreeLine: true,
                trailing: StatusPill(label, tone: tone),
                onTap: () => _orderActions(context, o, reload),
              );
            },
          );
        },
      ),
    );
  }
}

/// Editar ou apagar uma encomenda.
Future<void> _orderActions(
  BuildContext context,
  Json order,
  VoidCallback reload,
) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(order.str('code')),
            subtitle: Text(Formatters.money(order.amount('totalAmount'))),
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Editar'),
            onTap: () => Navigator.pop(context, 'edit'),
          ),
          ListTile(
            leading: const Icon(Icons.delete_outline, color: AppTheme.danger),
            title: const Text(
              'Apagar',
              style: TextStyle(color: AppTheme.danger),
            ),
            onTap: () => Navigator.pop(context, 'delete'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  if (choice == 'edit') await editOrder(context, order.str('id'));
  if (choice == 'delete' && context.mounted) {
    await deleteOrder(
      context,
      orderId: order.str('id'),
      code: order.str('code'),
    );
  }
  reload();
}

class _BottlesView extends StatelessWidget {
  const _BottlesView();

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    return AsyncView<(List<Json>, List<Json>)>(
      load: () async =>
          (await api.bottleBalances(), await api.returnedBottles()),
      builder: (context, data, reload) {
        final (rows, returned) = data;
        final totals = <String, Map<String, int>>{};
        for (final r in rows) {
          final holder = r.str('holderType');
          final state = r.str('physicalState');
          final map = totals.putIfAbsent(holder, () => {});
          map[state] = (map[state] ?? 0) + (r['quantity'] as num? ?? 0).toInt();
        }
        const holders = {
          'ARMAZEM': 'Armazém',
          'ENTREGADOR': 'Com entregadores',
          'CLIENTE': 'Em clientes',
        };
        final addButton = Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FilledButton.icon(
            onPressed: () => _stockEntry(context, reload),
            icon: const Icon(Icons.add),
            label: const Text('Dar entrada de garrafões'),
          ),
        );
        if (totals.isEmpty) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              addButton,
              const MessageView(
                icon: Icons.water_drop_outlined,
                title: 'Sem garrafões registados',
              ),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            addButton,
            for (final h in holders.entries)
              if (totals[h.key] != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Panel(
                    title: h.value,
                    child: Wrap(
                      spacing: 20,
                      runSpacing: 8,
                      children: [
                        for (final s in const {
                          'CHEIO': 'Cheios',
                          'VAZIO': 'Vazios',
                          'DANIFICADO': 'Danificados',
                        }.entries)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${totals[h.key]![s.key] ?? 0}',
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                s.value,
                                style: const TextStyle(
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
            // Recolhidos: de que cliente veio cada garrafão (controlo de danos).
            Panel(
              title: 'Recolhidos (${returned.length})',
              padding: EdgeInsets.zero,
              child: returned.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Quando o entregador recolhe um garrafão, aparece aqui com o cliente de onde veio.',
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                    )
                  : Column(
                      children: [
                        for (final b in returned.take(100))
                          ListTile(
                            dense: true,
                            leading: const Icon(
                              Icons.assignment_return_outlined,
                            ),
                            title: Text(
                              '${b.str('code')} · ${switch (b.str('physicalState')) {
                                'VAZIO' => 'Vazio',
                                'CHEIO' => 'Cheio',
                                'DANIFICADO' => 'Danificado',
                                final o => o,
                              }}',
                            ),
                            subtitle: Text(
                              'Último cliente: ${b.str('lastClientName')} · '
                              '${Formatters.dateTime(b.date('lastReturnedAt'))}',
                            ),
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            const _AllBottlesPanel(),
          ],
        );
      },
    );
  }
}

/// Todos os garrafões, com Editar (código e condição) e Apagar.
class _AllBottlesPanel extends StatelessWidget {
  const _AllBottlesPanel();

  static const _conditions = {
    'BOM': 'Bom',
    'DANIFICADO': 'Danificado',
    'INUTILIZAVEL': 'Inutilizável',
  };

  Future<void> _actions(BuildContext context, Json b) async {
    final code = b.str('code');
    final choice = await pickAction(context, code, const [
      ('edit', 'Editar', Icons.edit_outlined, false),
      ('delete', 'Apagar', Icons.delete_outline, true),
    ]);
    if (!context.mounted) return;
    final api = context.read<AppServices>().api;
    if (choice == 'delete') {
      final ok = await confirmDelete(
        context,
        'Apagar o garrafão $code?',
        'Sai do stock. Os movimentos antigos dele ficam.',
      );
      if (!ok || !context.mounted) return;
      await runAndNotify(
        context,
        () => api.deleteBottle(b.str('id')),
        'Garrafão $code apagado.',
      );
    } else if (choice == 'edit') {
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
      if (ok != true || newCode.isEmpty || !context.mounted) return;
      await runAndNotify(
        context,
        () =>
            api.updateBottle(b.str('id'), code: newCode, condition: condition),
        'Garrafão ${newCode.toUpperCase()} guardado.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    return AsyncView<List<Json>>(
      load: api.allBottles,
      builder: (context, bottles, reload) => Panel(
        title: 'Garrafões (${bottles.length})',
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (final b in bottles.take(300))
              ListTile(
                dense: true,
                leading: const Icon(Icons.water_drop_outlined),
                title: Text(b.str('code')),
                subtitle: Text(
                  '${_conditions[b.str('condition')] ?? b.str('condition')} · '
                  '${switch (b.str('holderType')) {
                    'ARMAZEM' => 'Armazém',
                    'CLIENTE' => 'Cliente',
                    'ENTREGADOR' => 'Entregador',
                    final o => o,
                  }}',
                ),
                trailing: const Icon(Icons.more_vert),
                onTap: () => _actions(context, b),
              ),
          ],
        ),
      ),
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
