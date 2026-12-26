import '../../core/utils/formats.dart';
import '../local/app_database.dart';
import '../models/bottle.dart';
import '../models/delivery.dart';
import '../models/finance.dart';
import 'bottle_repository.dart';
import 'finance_repository.dart';

/// Período do resumo financeiro do painel.
enum FinancePeriod {
  semana('Semana', 'a semana anterior'),
  mes('Mês', 'o mesmo período do mês anterior'),
  ano('Ano', 'o mesmo período do ano anterior');

  const FinancePeriod(this.label, this.comparedTo);
  final String label;

  /// Texto da comparação: "face a [comparedTo]".
  final String comparedTo;
}

/// Ganhos e gastos de um intervalo do gráfico (um dia ou um mês).
class FinanceBucket {
  const FinanceBucket({
    required this.start,
    required this.income,
    required this.expense,
    required this.isFuture,
  });

  /// Início do intervalo, em hora de Luanda.
  final DateTime start;
  final double income;
  final double expense;

  /// Intervalo ainda por acontecer (desenhado vazio).
  final bool isFuture;
}

/// Peso de uma categoria nos gastos do período.
class CategoryShare {
  const CategoryShare({required this.category, required this.amount});

  final String category;
  final double amount;
}

/// Resumo financeiro de um período, com o período anterior equivalente.
class FinancePeriodData {
  const FinancePeriodData({
    required this.period,
    required this.buckets,
    required this.income,
    required this.expense,
    required this.previousIncome,
    required this.previousExpense,
    required this.expensesByCategory,
  });

  final FinancePeriod period;
  final List<FinanceBucket> buckets;
  final double income;
  final double expense;
  final double previousIncome;
  final double previousExpense;
  final List<CategoryShare> expensesByCategory;

  double get result => income - expense;
  double get previousResult => previousIncome - previousExpense;
}

/// Dados operacionais e de contas a pagar do painel.
class DashboardData {
  const DashboardData({
    required this.todayDeliveries,
    required this.deliveriesToday,
    required this.deliveriesDone,
    required this.deliveriesFailed,
    required this.deliveriesPending,
    required this.deliveriesCancelled,
    required this.lateDeliveries,
    required this.openOrders,
    required this.ordersToday,
    required this.warehouse,
    required this.activeClients,
    required this.accumulatedBalance,
    required this.openPayables,
    required this.payablesOpenTotal,
    required this.overduePayables,
    required this.overdueTotal,
    required this.alertPayables,
    required this.dueNext7Days,
    required this.dueNext30Days,
    required this.recentMovements,
    this.monthIncome = 0,
    this.monthExpense = 0,
    this.monthPayablesOpen = 0,
  });

  /// Entregas de hoje e entregas em aberto de dias anteriores, por hora.
  final List<Delivery> todayDeliveries;
  final int deliveriesToday;
  final int deliveriesDone;
  final int deliveriesFailed;
  final int deliveriesPending;
  final int deliveriesCancelled;

  /// Entregas em aberto agendadas antes de hoje.
  final int lateDeliveries;
  final int openOrders;
  final int ordersToday;
  final BottleTotals warehouse;
  final int activeClients;

  /// Soma de todas as entradas menos todas as saídas registadas.
  final double accumulatedBalance;

  /// Contas em aberto: vencidas primeiro, depois por vencimento.
  final List<Payable> openPayables;
  final double payablesOpenTotal;
  final int overduePayables;
  final double overdueTotal;

  /// Contas cujo dia de alerta já chegou mas ainda não venceram.
  final int alertPayables;
  final double dueNext7Days;
  final double dueNext30Days;
  final List<FinanceMovement> recentMovements;

  /// Entradas e gastos registados no mês corrente.
  final double monthIncome;
  final double monthExpense;

  /// Contas a pagar com vencimento neste mês ainda por pagar.
  final double monthPayablesOpen;

  /// O que resta no mês: entradas menos gastos menos contas a pagar do mês.
  double get monthAvailable => monthIncome - monthExpense - monthPayablesOpen;
}

class DashboardRepository {
  DashboardRepository({
    required this.database,
    required this.finance,
    required this.bottles,
  });

  final AppDatabase database;
  final FinanceRepository finance;
  final BottleRepository bottles;

  static const _openDelivery = "('AGENDADA', 'EM_ROTA', 'REMARCADA')";

  static bool _isOpen(Delivery d) =>
      d.status == DeliveryStatus.agendada ||
      d.status == DeliveryStatus.emRota ||
      d.status == DeliveryStatus.remarcada;
  static const _luandaOffset = Duration(hours: 1);

  Future<DashboardData> load({DateTime? now}) async {
    final clock = (now ?? DateTime.now()).toUtc();
    final dayStart = _toUtc(_startOfDay(Formats.toLuanda(clock)));
    final dayEnd = dayStart.add(const Duration(days: 1));
    final db = database.db;

    final deliveriesFuture = db.rawQuery(
      'SELECT * FROM deliveries '
      'WHERE (scheduled_at >= ? AND scheduled_at < ?) '
      'OR (scheduled_at < ? AND status IN $_openDelivery) '
      'ORDER BY scheduled_at ASC',
      [
        dayStart.toIso8601String(),
        dayEnd.toIso8601String(),
        dayStart.toIso8601String(),
      ],
    );
    final ordersFuture = db.rawQuery(
      'SELECT '
      // Em aberto conta uma por cliente: só a próxima; as seguintes só
      // aparecem quando esta for entregue ou cancelada.
      "COUNT(DISTINCT CASE WHEN status NOT IN ('CONCLUIDA', 'CANCELADA') "
      'THEN client_id END) AS open, '
      'SUM(CASE WHEN created_at >= ? AND created_at < ? THEN 1 ELSE 0 END) AS today '
      'FROM orders',
      [dayStart.toIso8601String(), dayEnd.toIso8601String()],
    );
    final balanceFuture = db.rawQuery(
      "SELECT COALESCE(SUM(CASE WHEN movement_type = 'ENTRADA' THEN amount "
      "ELSE -amount END), 0) AS balance FROM finance_movements",
    );
    final clientsFuture = db.rawQuery(
      "SELECT COUNT(*) AS total FROM clients "
      "WHERE status = 'ATIVO' AND deleted_at IS NULL",
    );
    final payablesFuture = finance.payables(onlyOpen: true);
    final warehouseFuture = bottles.totalsFor(HolderType.armazem);
    final movementsFuture = finance.movements(limit: 6);
    final luandaToday = Formats.toLuanda(clock);
    final monthStart = _toUtc(
      DateTime.utc(luandaToday.year, luandaToday.month),
    );
    final monthEnd = _toUtc(
      DateTime.utc(luandaToday.year, luandaToday.month + 1),
    );
    final monthFlowFuture = db.rawQuery(
      "SELECT COALESCE(SUM(CASE WHEN movement_type = 'ENTRADA' THEN amount "
      'ELSE 0 END), 0) AS income, '
      "COALESCE(SUM(CASE WHEN movement_type = 'SAIDA' THEN amount "
      'ELSE 0 END), 0) AS expense '
      'FROM finance_movements WHERE occurred_at >= ? AND occurred_at < ?',
      [monthStart.toIso8601String(), monthEnd.toIso8601String()],
    );

    // Por fazer: só a mais próxima de cada cliente (a lista vem por data).
    final seen = <String>{};
    final deliveries = [
      for (final d in (await deliveriesFuture).map(Delivery.fromDbMap))
        if (!_isOpen(d) || seen.add(d.clientId)) d,
    ];
    final today = deliveries.where((d) {
      final at = d.scheduledAt.toUtc();
      return !at.isBefore(dayStart) && at.isBefore(dayEnd);
    }).toList();
    final orders = (await ordersFuture).first;

    final payables = await payablesFuture;
    int rank(Payable p) => switch (p.statusAt(clock)) {
      PayableStatus.vencida => 0,
      PayableStatus.aVencer => 1,
      _ => 2,
    };
    payables.sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      return byRank != 0 ? byRank : a.dueDate.compareTo(b.dueDate);
    });
    double dueWithin(int days) {
      final limit = clock.add(Duration(days: days));
      return payables
          .where((p) {
            final dueDate = p.dueDate.toUtc();
            return !dueDate.isBefore(clock) && !dueDate.isAfter(limit);
          })
          .fold(0.0, (sum, p) => sum + p.outstanding);
    }

    final overdue = payables.where(
      (p) => p.statusAt(clock) == PayableStatus.vencida,
    );

    return DashboardData(
      todayDeliveries: deliveries,
      deliveriesToday: today.length,
      deliveriesDone: today
          .where(
            (d) =>
                d.status == DeliveryStatus.concluida ||
                d.status == DeliveryStatus.parcial,
          )
          .length,
      deliveriesFailed: today
          .where((d) => d.status == DeliveryStatus.falhada)
          .length,
      deliveriesPending: today
          .where(
            (d) =>
                d.status == DeliveryStatus.agendada ||
                d.status == DeliveryStatus.emRota ||
                d.status == DeliveryStatus.remarcada,
          )
          .length,
      deliveriesCancelled: today
          .where((d) => d.status == DeliveryStatus.cancelada)
          .length,
      lateDeliveries: deliveries.length - today.length,
      openOrders: (orders['open'] as int?) ?? 0,
      ordersToday: (orders['today'] as int?) ?? 0,
      warehouse: await warehouseFuture,
      activeClients: ((await clientsFuture).first['total'] as int?) ?? 0,
      accumulatedBalance:
          ((await balanceFuture).first['balance'] as num?)?.toDouble() ?? 0,
      openPayables: payables,
      payablesOpenTotal: payables.fold(0.0, (sum, p) => sum + p.outstanding),
      overduePayables: overdue.length,
      overdueTotal: overdue.fold(0.0, (sum, p) => sum + p.outstanding),
      alertPayables: payables
          .where((p) => p.statusAt(clock) == PayableStatus.aVencer)
          .length,
      dueNext7Days: dueWithin(7),
      dueNext30Days: dueWithin(30),
      recentMovements: await movementsFuture,
      monthIncome:
          ((await monthFlowFuture).first['income'] as num?)?.toDouble() ?? 0,
      monthExpense:
          ((await monthFlowFuture).first['expense'] as num?)?.toDouble() ?? 0,
      monthPayablesOpen: payables
          .where((p) {
            final due = p.dueDate.toUtc();
            return !due.isBefore(monthStart) && due.isBefore(monthEnd);
          })
          .fold(0.0, (sum, p) => sum + p.outstanding),
    );
  }

  /// Ganhos e gastos do período, por dia (semana, mês) ou por mês (ano),
  /// comparados com o período anterior até ao mesmo ponto.
  Future<FinancePeriodData> financePeriod(
    FinancePeriod period, {
    DateTime? now,
  }) async {
    final luandaNow = Formats.toLuanda((now ?? DateTime.now()).toUtc());
    final today = _startOfDay(luandaNow);
    final elapsed = luandaNow.difference(today);

    // Intervalo atual [start, end) e o anterior equivalente, em hora de Luanda.
    final (
      DateTime start,
      DateTime end,
      DateTime prevStart,
      DateTime prevEnd,
    ) = switch (period) {
      FinancePeriod.semana => (
        today.subtract(const Duration(days: 6)),
        today.add(const Duration(days: 1)),
        today.subtract(const Duration(days: 13)),
        today.subtract(const Duration(days: 6)),
      ),
      FinancePeriod.mes => (
        DateTime.utc(today.year, today.month),
        DateTime.utc(today.year, today.month + 1),
        DateTime.utc(today.year, today.month - 1),
        _sameMomentIn(
          DateTime.utc(today.year, today.month - 1),
          today,
          elapsed,
        ),
      ),
      FinancePeriod.ano => (
        DateTime.utc(today.year),
        DateTime.utc(today.year + 1),
        DateTime.utc(today.year - 1),
        DateTime.utc(today.year - 1, today.month, today.day).add(elapsed),
      ),
    };

    final rows = await database.db.rawQuery(
      'SELECT movement_type, amount, occurred_at, category FROM finance_movements '
      'WHERE occurred_at >= ? AND occurred_at < ?',
      [_toUtc(prevStart).toIso8601String(), _toUtc(end).toIso8601String()],
    );

    final byMonth = period == FinancePeriod.ano;
    final buckets = <DateTime, List<double>>{};
    for (var at = start; at.isBefore(end);) {
      buckets[at] = [0, 0];
      at = byMonth
          ? DateTime.utc(at.year, at.month + 1)
          : at.add(const Duration(days: 1));
    }

    var income = 0.0, expense = 0.0, prevIncome = 0.0, prevExpense = 0.0;
    final categories = <String, double>{};
    for (final row in rows) {
      final at = Formats.toLuanda(
        DateTime.tryParse(row['occurred_at']?.toString() ?? '') ?? DateTime(0),
      );
      final amount = (row['amount'] as num?)?.toDouble() ?? 0;
      final isIncome = row['movement_type'] == MovementType.entrada.code;

      if (!at.isBefore(start) && at.isBefore(end)) {
        isIncome ? income += amount : expense += amount;
        final key = byMonth ? DateTime.utc(at.year, at.month) : _startOfDay(at);
        final bucket = buckets[key];
        if (bucket != null) bucket[isIncome ? 0 : 1] += amount;
        if (!isIncome) {
          final name = (row['category'] as String?)?.trim();
          final category = (name == null || name.isEmpty)
              ? 'Sem categoria'
              : name;
          categories[category] = (categories[category] ?? 0) + amount;
        }
      } else if (!at.isBefore(prevStart) && at.isBefore(prevEnd)) {
        isIncome ? prevIncome += amount : prevExpense += amount;
      }
    }

    final shares =
        categories.entries
            .map((e) => CategoryShare(category: e.key, amount: e.value))
            .toList()
          ..sort((a, b) => b.amount.compareTo(a.amount));

    return FinancePeriodData(
      period: period,
      buckets: [
        for (final entry in buckets.entries)
          FinanceBucket(
            start: entry.key,
            income: entry.value[0],
            expense: entry.value[1],
            isFuture: entry.key.isAfter(today),
          ),
      ],
      income: income,
      expense: expense,
      previousIncome: prevIncome,
      previousExpense: prevExpense,
      expensesByCategory: shares,
    );
  }

  /// Datas "em hora de Luanda" são guardadas como UTC deslocado; converte de volta.
  static DateTime _toUtc(DateTime luanda) => luanda.subtract(_luandaOffset);

  static DateTime _startOfDay(DateTime luanda) =>
      DateTime.utc(luanda.year, luanda.month, luanda.day);

  /// O mesmo dia e hora de [today] dentro do mês que começa em [monthStart],
  /// limitado ao fim desse mês (ex.: 31 de março → 28/29 de fevereiro).
  static DateTime _sameMomentIn(
    DateTime monthStart,
    DateTime today,
    Duration elapsed,
  ) {
    final lastDay = DateTime.utc(monthStart.year, monthStart.month + 1, 0).day;
    final day = today.day > lastDay ? lastDay : today.day;
    return DateTime.utc(monthStart.year, monthStart.month, day).add(elapsed);
  }
}

/// Contagens da barra lateral: encomendas por confirmar e entregas de hoje
/// por efetuar.
class NavCounts {
  const NavCounts({this.ordersToConfirm = 0, this.deliveriesOpen = 0});

  final int ordersToConfirm;
  final int deliveriesOpen;
}

extension DashboardNavCounts on DashboardRepository {
  Future<NavCounts> navCounts({DateTime? now}) async {
    final clock = (now ?? DateTime.now()).toUtc();
    final luanda = Formats.toLuanda(clock);
    final dayEnd = DateTime.utc(
      luanda.year,
      luanda.month,
      luanda.day + 1,
    ).subtract(const Duration(hours: 1));
    final db = database.db;
    final orders = await db.rawQuery(
      "SELECT COUNT(*) AS total FROM orders WHERE status = 'NOVA'",
    );
    final deliveries = await db.rawQuery(
      'SELECT COUNT(DISTINCT client_id) AS total FROM deliveries '
      "WHERE status IN ('AGENDADA', 'EM_ROTA', 'REMARCADA') "
      'AND scheduled_at < ?',
      [dayEnd.toIso8601String()],
    );
    return NavCounts(
      ordersToConfirm: (orders.first['total'] as num?)?.toInt() ?? 0,
      deliveriesOpen: (deliveries.first['total'] as num?)?.toInt() ?? 0,
    );
  }
}
