import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/remote/gestao_api.dart';
import '../forms.dart';
import '../labels.dart';
import '../widgets/common.dart';

/// Financeiro: resumo do mês, contas a pagar e últimos movimentos.
class FinanceTab extends StatelessWidget {
  const FinanceTab({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    final now = DateTime.now();
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showFormSheet(context, const NewMovementForm()),
        icon: const Icon(Icons.swap_vert),
        label: const Text('Movimento'),
      ),
      body: AsyncView<List<Object>>(
        load: () => Future.wait<Object>([
          api.financeSummary(
            DateTime(now.year, now.month),
            DateTime(now.year, now.month + 1),
          ),
          api.openOccurrences(),
          api.movements(size: 30),
        ]),
        builder: (context, data, reload) {
          final summary = data[0] as Json;
          final occurrences = data[1] as List<Json>;
          final movements = data[2] as List<Json>;
          final categories = [
            for (final c in (summary['byCategory'] as List? ?? const []))
              if (c is Map && c['type'] == 'SAIDA')
                Map<String, dynamic>.from(c),
          ]..sort((a, b) => b.amount('total').compareTo(a.amount('total')));
          final totalOut = summary.amount('totalOut');

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Panel(
                title: Formatters.monthYear(now),
                child: Row(
                  children: [
                    _Figure(
                      'Entradas',
                      summary.amount('totalIn'),
                      AppTheme.primaryBright,
                    ),
                    _Figure('Saídas', totalOut, const Color(0xFFEB6834)),
                    _Figure(
                      'Resultado',
                      summary.amount('balance'),
                      AppTheme.textPrimary,
                    ),
                  ],
                ),
              ),
              if (categories.isNotEmpty) ...[
                const SizedBox(height: 12),
                Panel(
                  title: 'Saídas por categoria',
                  child: Column(
                    children: [
                      for (final c in categories.take(5))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(child: Text(c.str('name'))),
                                  Text(
                                    Formatters.money(c.amount('total')),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: totalOut == 0
                                      ? 0
                                      : c.amount('total') / totalOut,
                                  minHeight: 6,
                                  color: const Color(0xFFEB6834),
                                  backgroundColor: AppTheme.softBlue,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Panel(
                title: 'Contas a pagar',
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: occurrences.isEmpty
                    ? const MessageView(
                        icon: Icons.check_circle_outline,
                        title: 'Nada por pagar',
                      )
                    : Column(
                        children: [
                          for (final o in occurrences)
                            Builder(
                              builder: (context) {
                                final occ = Map<String, dynamic>.from(
                                  o['occurrence'] as Map? ?? const {},
                                );
                                final (label, tone, icon) = Labels.occurrence(
                                  occ.str('status'),
                                );
                                final due = occ.amount('confirmedAmount') > 0
                                    ? occ.amount('confirmedAmount')
                                    : occ.amount('expectedAmount');
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(o.str('payableName')),
                                  subtitle: Text(
                                    '${o.str('payee')} · ${Formatters.date(DateTime.tryParse(occ.str('dueDate')))}',
                                  ),
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        Formatters.money(
                                          math.max(
                                            0,
                                            due - occ.amount('paidAmount'),
                                          ),
                                        ),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      StatusPill(label, tone: tone, icon: icon),
                                    ],
                                  ),
                                  onTap: () => _payableActions(context, o),
                                );
                              },
                            ),
                        ],
                      ),
              ),
              const SizedBox(height: 12),
              Panel(
                title: 'Últimos movimentos',
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: movements.isEmpty
                    ? const MessageView(
                        icon: Icons.receipt_long,
                        title: 'Sem movimentos',
                      )
                    : Column(
                        children: [
                          for (final m in movements)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                m.str('movementType') == 'ENTRADA'
                                    ? Icons.south_west_rounded
                                    : Icons.north_east_rounded,
                                color: m.str('movementType') == 'ENTRADA'
                                    ? AppTheme.primaryBright
                                    : const Color(0xFFEB6834),
                              ),
                              title: Text(m.str('description')),
                              subtitle: Text(
                                '${Labels.paymentMethods[m.str('paymentMethod')] ?? ''} · ${Formatters.dateTime(m.date('occurredAt'))}',
                              ),
                              trailing: Text(
                                '${m.str('movementType') == 'ENTRADA' ? '+' : '−'}${Formatters.money(m.amount('amount'))}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onTap: () => _movementActions(context, m),
                            ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

Future<void> _movementActions(BuildContext context, Json m) async {
  final choice = await pickAction(context, m.str('description'), const [
    ('edit', 'Editar', Icons.edit_outlined, false),
    ('delete', 'Apagar', Icons.delete_outline, true),
  ]);
  if (!context.mounted) return;
  if (choice == 'edit') {
    await showFormSheet<bool>(context, NewMovementForm(editing: m));
  } else if (choice == 'delete') {
    final ok = await confirmDelete(
      context,
      'Apagar este movimento?',
      '${m.str('description')} (${Formatters.money(m.amount('amount'))}) '
          'deixa de contar no saldo.',
    );
    if (!ok || !context.mounted) return;
    await runAndNotify(
      context,
      () => context.read<AppServices>().api.deleteMovement(m.str('id')),
      'Movimento apagado.',
    );
  }
}

Future<void> _payableActions(BuildContext context, Json item) async {
  final name = item.str('payableName');
  final choice = await pickAction(context, name, const [
    ('pay', 'Pagar', Icons.payments_outlined, false),
    ('edit', 'Editar', Icons.edit_outlined, false),
    ('delete', 'Apagar', Icons.delete_outline, true),
  ]);
  if (!context.mounted) return;
  if (choice == 'pay') {
    await payOccurrence(context, item);
  } else if (choice == 'edit') {
    await showFormSheet<bool>(context, EditPayableForm(item: item));
  } else if (choice == 'delete') {
    final ok = await confirmDelete(
      context,
      'Apagar a conta $name?',
      'A conta e os vencimentos dela deixam de existir. Os pagamentos já '
          'feitos ficam nos movimentos.',
    );
    if (!ok || !context.mounted) return;
    final payableId = Map<String, dynamic>.from(
      item['occurrence'] as Map? ?? const {},
    ).str('payableId');
    await runAndNotify(
      context,
      () => context.read<AppServices>().api.deletePayable(payableId),
      'Conta $name apagada.',
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value, this.color);

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: AnimatedAmount(
              value: value,
              format: Formatters.compactMoney,
              style: TextStyle(
                color: color,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
