import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/remote/gestao_api.dart';
import '../delivery_details.dart';
import '../forms.dart';
import '../labels.dart';
import '../widgets/common.dart';

class _DashboardData {
  const _DashboardData({
    required this.today,
    required this.month,
    required this.occurrences,
    required this.dailyIn,
    required this.dailyOut,
    required this.recent,
  });

  /// Próxima entrega por fazer de cada cliente (para os atrasos).
  final List<Json> recent;

  final List<Json> today;
  final Json month;
  final List<Json> occurrences;

  /// Entradas e saídas por dia do mês atual (índice 0 = dia 1).
  final List<double> dailyIn;
  final List<double> dailyOut;
}

/// Painel: responde a "como está o dia?" e "como está o dinheiro?".
class DashboardTab extends StatelessWidget {
  const DashboardTab({super.key, required this.onNavigate});

  final ValueChanged<int> onNavigate;

  Future<_DashboardData> _load(GestaoApi api) async {
    final now = DateTime.now();
    final dayStart = DateTime(now.year, now.month, now.day);
    final monthStart = DateTime(now.year, now.month);
    final monthEnd = DateTime(now.year, now.month + 1);
    final results = await Future.wait([
      api.doneDeliveries(days: 1),
      api.financeSummary(monthStart, monthEnd),
      api.openOccurrences(),
      api.movements(size: 300),
      api.nextDeliveries(),
    ]);
    final days = DateTime(now.year, now.month + 1, 0).day;
    final dailyIn = List<double>.filled(days, 0);
    final dailyOut = List<double>.filled(days, 0);
    for (final m in results[3] as List<Json>) {
      final at = m.date('occurredAt');
      if (at == null || at.isBefore(monthStart) || !at.isBefore(monthEnd))
        continue;
      final amount = m.amount('amount');
      if (m.str('movementType') == 'ENTRADA') {
        dailyIn[at.day - 1] += amount;
      } else {
        dailyOut[at.day - 1] += amount;
      }
    }
    // Hoje: as feitas hoje e, de cada cliente, a próxima até hoje (as
    // atrasadas incluídas). Um cliente com 10 por fazer conta 1.
    final next = results[4] as List<Json>;
    final doneToday = [
      for (final d in results[0] as List<Json>)
        if ((d.date('completedAt') ?? GestaoApi.dayOf(d))?.isAfter(dayStart) ??
            false)
          d,
    ];
    return _DashboardData(
      today: [
        for (final d in next)
          if (Labels.lateDays(d) >= 0) d,
        ...doneToday,
      ],
      month: results[1] as Json,
      occurrences: results[2] as List<Json>,
      dailyIn: dailyIn,
      dailyOut: dailyOut,
      recent: results[4] as List<Json>,
    );
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    return AsyncView<_DashboardData>(
      load: () => _load(api),
      builder: (context, data, reload) {
        final done = data.today
            .where(
              (d) => const {'CONCLUIDA', 'PARCIAL'}.contains(d.str('status')),
            )
            .length;
        final onRoute = data.today
            .where((d) => d.str('status') == 'EM_ROTA')
            .length;
        final failed = data.today
            .where((d) => d.str('status') == 'FALHADA')
            .length;
        final overdue = data.occurrences
            .where((o) => (o['occurrence'] as Map?)?['status'] == 'VENCIDA')
            .toList();
        final week = DateTime.now().add(const Duration(days: 7));
        double outstanding(Json o) {
          final occ = Map<String, dynamic>.from(
            o['occurrence'] as Map? ?? const {},
          );
          final due = occ.amount('confirmedAmount') > 0
              ? occ.amount('confirmedAmount')
              : occ.amount('expectedAmount');
          return math.max(0, due - occ.amount('paidAmount'));
        }

        final dueWeek = data.occurrences
            .where((o) {
              final due = DateTime.tryParse(
                '${(o['occurrence'] as Map?)?['dueDate']}',
              );
              return due != null && !due.isAfter(week);
            })
            .fold<double>(0, (s, o) => s + outstanding(o));

        final late = [
          for (final d in data.recent)
            if (Labels.lateDays(d) > 0) d,
        ];
        final dueToday = [
          for (final d in data.recent)
            if (Labels.lateDays(d) == 0) d,
        ];

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${Formatters.greeting(DateTime.now())} · ${Formatters.date(DateTime.now())}',
              style: const TextStyle(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            if (late.isNotEmpty || dueToday.isNotEmpty) ...[
              _DeadlineAlert(
                late: late,
                dueToday: dueToday,
                onTap: () => onNavigate(1),
              ),
              const SizedBox(height: 12),
            ],
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.75,
              children: [
                _Kpi(
                  value: '$done/${data.today.length}',
                  label: 'Entregas hoje',
                  icon: Icons.local_shipping_rounded,
                  color: const Color(0xFF1E8E5A),
                  onTap: () => onNavigate(1),
                ),
                _Kpi(
                  value: '$onRoute',
                  label: failed > 0
                      ? 'Em rota · $failed falhada(s)'
                      : 'Em rota agora',
                  icon: Icons.route_rounded,
                  color: const Color(0xFFF59E0B),
                  onTap: () => onNavigate(1),
                ),
                _Kpi(
                  value: '${overdue.length}',
                  label: 'Contas vencidas',
                  icon: Icons.warning_rounded,
                  color: overdue.isEmpty
                      ? const Color(0xFF64748B)
                      : const Color(0xFFEF5B5B),
                  onTap: () => onNavigate(3),
                ),
                _Kpi(
                  value: Formatters.compactMoney(dueWeek),
                  label: 'A pagar em 7 dias',
                  icon: Icons.event_note_rounded,
                  color: AppTheme.primaryBright,
                  onTap: () => onNavigate(3),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _MonthBand(
              month: data.month,
              dailyIn: data.dailyIn,
              dailyOut: data.dailyOut,
            ),
            const SizedBox(height: 14),
            Panel(
              title: 'Entregas de hoje',
              action: TextButton(
                onPressed: () => onNavigate(1),
                child: const Text('Ver todas'),
              ),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: data.today.isEmpty
                  ? const MessageView(
                      icon: Icons.event_available,
                      title: 'Sem entregas para hoje',
                    )
                  : Column(
                      children: [
                        for (final d in data.today.take(5))
                          _DeliveryLine(delivery: d),
                        if (data.today.length > 5)
                          Text(
                            'E mais ${data.today.length - 5}',
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 14),
            Panel(
              title: 'Contas a pagar',
              action: TextButton(
                onPressed: () => onNavigate(3),
                child: const Text('Ver todas'),
              ),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: data.occurrences.isEmpty
                  ? const MessageView(
                      icon: Icons.check_circle_outline,
                      title: 'Nada por pagar',
                    )
                  : Column(
                      children: [
                        for (final o in data.occurrences.take(4))
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(o.str('payableName')),
                            subtitle: Text(
                              'Vence ${Formatters.date(DateTime.tryParse('${(o['occurrence'] as Map?)?['dueDate']}'))}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  Formatters.money(outstanding(o)),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Pagar',
                                  onPressed: () => payOccurrence(context, o),
                                  icon: const Icon(Icons.payments_outlined),
                                ),
                              ],
                            ),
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

class _Kpi extends StatelessWidget {
  const _Kpi({
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String value;
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        value,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Faixa azul: resultado do mês, entradas/saídas e mini-barras por dia.
class _MonthBand extends StatelessWidget {
  const _MonthBand({
    required this.month,
    required this.dailyIn,
    required this.dailyOut,
  });

  final Json month;
  final List<double> dailyIn;
  final List<double> dailyOut;

  @override
  Widget build(BuildContext context) {
    final income = month.amount('totalIn');
    final expense = month.amount('totalOut');
    final top = [...dailyIn, ...dailyOut].fold<double>(0, math.max);
    const white70 = Color(0xB3FFFFFF);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          colors: [Color(0xFF1565F5), Color(0xFF2B8CFF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Resultado de ${Formatters.monthYear(DateTime.now())}',
            style: const TextStyle(color: white70, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          AnimatedAmount(
            value: income - expense,
            format: Formatters.signedMoney,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '↓ Entradas ${Formatters.compactMoney(income)}   ↑ Saídas ${Formatters.compactMoney(expense)}',
            style: const TextStyle(color: white70),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 64,
            child: top == 0
                ? const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Sem movimentos este mês.',
                      style: TextStyle(color: white70),
                    ),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < dailyIn.length; i++)
                        Expanded(
                          child: Tooltip(
                            message:
                                'Dia ${i + 1}: +${Formatters.money(dailyIn[i])} / −${Formatters.money(dailyOut[i])}',
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 1,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Container(
                                    height: math.max(
                                      dailyIn[i] / top * 60,
                                      dailyIn[i] > 0 ? 2 : 0,
                                    ),
                                    decoration: const BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.vertical(
                                        top: Radius.circular(2),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _DeliveryLine extends StatelessWidget {
  const _DeliveryLine({required this.delivery});

  final Json delivery;

  @override
  Widget build(BuildContext context) {
    final (label, tone, icon) = Labels.deliveryState(delivery);
    final late = Labels.lateDays(delivery) > 0;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        delivery.str('clientName', 'Cliente'),
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        Labels.when(delivery),
        style: late
            ? const TextStyle(
                color: AppTheme.danger,
                fontWeight: FontWeight.w700,
              )
            : null,
      ),
      trailing: StatusPill(label, tone: tone, icon: icon),
      onTap: () => openDeliveryDetails(context, delivery),
    );
  }
}

/// Alerta em destaque: entregas expiradas ou a expirar (até às 23:59).
class _DeadlineAlert extends StatelessWidget {
  const _DeadlineAlert({
    required this.late,
    required this.dueToday,
    required this.onTap,
  });

  /// Próxima entrega de cada cliente, já com o dia passado.
  final List<Json> late;
  final List<Json> dueToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final danger = late.isNotEmpty;
    final fg = danger ? AppTheme.danger : const Color(0xFFC2410C);
    final bg = danger ? const Color(0xFFFEE2E2) : const Color(0xFFFFEDD5);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                danger ? Icons.event_busy_outlined : Icons.alarm_rounded,
                color: fg,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (late.isNotEmpty) ...[
                      Text(
                        late.length == 1
                            ? '1 entrega atrasada'
                            : '${late.length} entregas atrasadas',
                        style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      for (final d in late.take(4))
                        Text(
                          '${d.str('clientName', 'Cliente')} · ${Labels.when(d)}',
                          style: TextStyle(color: fg),
                        ),
                      if (late.length > 4)
                        Text(
                          'E mais ${late.length - 4}',
                          style: TextStyle(color: fg),
                        ),
                    ],
                    if (dueToday.isNotEmpty)
                      Text(
                        dueToday.length == 1
                            ? 'Para hoje: ${dueToday.first.str('clientName', 'Cliente')}'
                            : '${dueToday.length} entregas para hoje',
                        style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}
