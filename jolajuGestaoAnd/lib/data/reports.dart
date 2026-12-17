import '../core/utils/formatters.dart';
import 'remote/gestao_api.dart';

/// Tipos de relatório.
enum ReportKind { deliveries, financial, payables, clients, bottles }

/// Formato de um indicador.
enum StatFormat { integer, money, percent }

/// Indicador do resumo, com o valor do período anterior equivalente.
class ReportStat {
  const ReportStat({
    required this.label,
    required this.value,
    this.previous,
    this.format = StatFormat.integer,
    this.upIsGood = true,
    this.note,
  });

  final String label;
  final double value;
  final double? previous;
  final StatFormat format;

  /// Se subir é bom (entradas) ou mau (gastos, falhadas).
  final bool upIsGood;
  final String? note;
}

class ReportColumn {
  const ReportColumn(this.label, {this.numeric = false});

  final String label;
  final bool numeric;
}

/// Tabela já formatada para mostrar.
class ReportTable {
  const ReportTable({
    required this.title,
    required this.columns,
    required this.rows,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<ReportColumn> columns;
  final List<List<String>> rows;
}

class LocalReport {
  const LocalReport({
    required this.stats,
    required this.groups,
    required this.details,
  });

  final List<ReportStat> stats;
  final List<ReportTable> groups;
  final ReportTable details;
}

/// Relatórios calculados com os dados guardados no telemóvel (sem rede).
/// [from] e [to] são dias de calendário, ambos incluídos.
class ReportsBuilder {
  ReportsBuilder(this.api);

  final GestaoApi api;

  static const _detailLimit = 300;
  static const _done = {'CONCLUIDA', 'PARCIAL'};

  Future<LocalReport> build(
    ReportKind kind, {
    required DateTime from,
    required DateTime to,
  }) {
    final a = DateTime(from.year, from.month, from.day);
    final b = DateTime(to.year, to.month, to.day).add(const Duration(days: 1));
    // Período anterior com a mesma duração, para comparar.
    final pa = a.subtract(b.difference(a));
    return switch (kind) {
      ReportKind.deliveries => _deliveries(a, b, pa),
      ReportKind.financial => _financial(a, b, pa),
      ReportKind.payables => _payables(a, b),
      ReportKind.clients => _clients(a, b, pa),
      ReportKind.bottles => _bottles(),
    };
  }

  static bool _in(DateTime? at, DateTime a, DateTime b) =>
      at != null && !at.isBefore(a) && at.isBefore(b);

  static String _d(DateTime? at) => Formatters.date(at);
  static String _m(double v) => Formatters.money(v);
  static String _i(num v) => Formatters.integer(v);

  /// Linhas de um agrupamento (rótulo → quantidade), da maior para a menor.
  static List<List<String>> _rank(Map<String, double> m, {bool money = false}) {
    final e = m.entries.toList()..sort((x, y) => y.value.compareTo(x.value));
    return [
      for (final x in e)
        [x.key.isEmpty ? '—' : x.key, money ? _m(x.value) : _i(x.value)],
    ];
  }

  // ------------------------------------------------------------- Entregas

  Future<LocalReport> _deliveries(DateTime a, DateTime b, DateTime pa) async {
    final all = await api.local.all(GestaoApi.delivery_);
    DateTime? when(Json d) =>
        d.date('rescheduledFor') ?? d.date('scheduledFor');
    final now = all.where((d) => _in(when(d), a, b)).toList()
      ..sort((x, y) => when(y)!.compareTo(when(x)!));
    final before = all.where((d) => _in(when(d), pa, a)).toList();

    int done(List<Json> l) =>
        l.where((d) => _done.contains(d.str('status'))).length;
    int failed(List<Json> l) =>
        l.where((d) => d.str('status') == 'FALHADA').length;
    double cash(List<Json> l) =>
        l.fold(0.0, (s, d) => s + d.amount('amountCollected'));
    double rate(List<Json> l) => l.isEmpty ? 0 : done(l) * 100 / l.length;

    final byStatus = <String, double>{};
    final byCourier = <String, double>{};
    for (final d in now) {
      final status = d.str('status');
      byStatus[_statusLabel(status)] =
          (byStatus[_statusLabel(status)] ?? 0) + 1;
      if (_done.contains(status)) {
        final c = d.str('courierName', 'Sem entregador');
        byCourier[c] = (byCourier[c] ?? 0) + 1;
      }
    }
    return LocalReport(
      stats: [
        ReportStat(
          label: 'Entregas',
          value: now.length.toDouble(),
          previous: before.length.toDouble(),
        ),
        ReportStat(
          label: 'Feitas',
          value: done(now).toDouble(),
          previous: done(before).toDouble(),
        ),
        ReportStat(
          label: 'Falhadas',
          value: failed(now).toDouble(),
          previous: failed(before).toDouble(),
          upIsGood: false,
        ),
        ReportStat(
          label: 'Taxa de sucesso',
          value: rate(now),
          previous: rate(before),
          format: StatFormat.percent,
        ),
        ReportStat(
          label: 'Recebido',
          value: cash(now),
          previous: cash(before),
          format: StatFormat.money,
        ),
      ],
      groups: [
        ReportTable(
          title: 'Por estado',
          columns: const [
            ReportColumn('Estado'),
            ReportColumn('Entregas', numeric: true),
          ],
          rows: _rank(byStatus),
        ),
        ReportTable(
          title: 'Feitas por entregador',
          columns: const [
            ReportColumn('Entregador'),
            ReportColumn('Entregas', numeric: true),
          ],
          rows: _rank(byCourier),
        ),
      ],
      details: ReportTable(
        title: 'Entregas',
        columns: const [
          ReportColumn('Dia'),
          ReportColumn('Cliente'),
          ReportColumn('Entregador'),
          ReportColumn('Estado'),
          ReportColumn('Valor (AOA)', numeric: true),
        ],
        rows: [
          for (final d in now.take(_detailLimit))
            [
              _d(when(d)),
              d.str('clientName', '—'),
              d.str('courierName', '—'),
              _statusLabel(d.str('status')),
              _m(d.amount('amountCollected')),
            ],
        ],
      ),
    );
  }

  static String _statusLabel(String s) => switch (s) {
    'CONCLUIDA' => 'Feita',
    'PARCIAL' => 'Parcial',
    'FALHADA' => 'Falhada',
    'CANCELADA' => 'Cancelada',
    'EM_ROTA' => 'Em rota',
    'ATRIBUIDA' => 'Atribuída',
    _ => 'Por fazer',
  };

  // ----------------------------------------------------------- Financeiro

  Future<LocalReport> _financial(DateTime a, DateTime b, DateTime pa) async {
    final names = {
      for (final c in await api.categories()) c.str('id'): c.str('name'),
    };
    final all = await api.local.all(GestaoApi.movement_);
    final now = all.where((m) => _in(m.date('occurredAt'), a, b)).toList()
      ..sort((x, y) => y.str('occurredAt').compareTo(x.str('occurredAt')));
    final before = all.where((m) => _in(m.date('occurredAt'), pa, a)).toList();

    bool isIn(Json m) => m.str('movementType') == 'ENTRADA';
    double sum(List<Json> l, bool entrada) => l
        .where((m) => isIn(m) == entrada)
        .fold(0.0, (s, m) => s + m.amount('amount'));
    String category(Json m) =>
        names[m.str('categoryId')] ?? m.str('category', 'Outros');

    final ins = <String, double>{}, outs = <String, double>{};
    for (final m in now) {
      final t = isIn(m) ? ins : outs;
      t[category(m)] = (t[category(m)] ?? 0) + m.amount('amount');
    }
    final totalIn = sum(now, true), totalOut = sum(now, false);
    final prevIn = sum(before, true), prevOut = sum(before, false);
    return LocalReport(
      stats: [
        ReportStat(
          label: 'Entradas',
          value: totalIn,
          previous: prevIn,
          format: StatFormat.money,
        ),
        ReportStat(
          label: 'Saídas',
          value: totalOut,
          previous: prevOut,
          format: StatFormat.money,
          upIsGood: false,
        ),
        ReportStat(
          label: 'Saldo',
          value: totalIn - totalOut,
          previous: prevIn - prevOut,
          format: StatFormat.money,
        ),
        ReportStat(
          label: 'Movimentos',
          value: now.length.toDouble(),
          previous: before.length.toDouble(),
        ),
      ],
      groups: [
        ReportTable(
          title: 'Entradas por origem',
          columns: const [
            ReportColumn('Categoria'),
            ReportColumn('Valor (AOA)', numeric: true),
          ],
          rows: _rank(ins, money: true),
        ),
        ReportTable(
          title: 'Saídas por destino',
          columns: const [
            ReportColumn('Categoria'),
            ReportColumn('Valor (AOA)', numeric: true),
          ],
          rows: _rank(outs, money: true),
        ),
      ],
      details: ReportTable(
        title: 'Movimentos',
        columns: const [
          ReportColumn('Dia'),
          ReportColumn('Tipo'),
          ReportColumn('Categoria'),
          ReportColumn('Descrição'),
          ReportColumn('Valor (AOA)', numeric: true),
        ],
        rows: [
          for (final m in now.take(_detailLimit))
            [
              _d(m.date('occurredAt')),
              isIn(m) ? 'Entrada' : 'Saída',
              category(m),
              m.str('description', '—'),
              _m(m.amount('amount')),
            ],
        ],
      ),
    );
  }

  // ------------------------------------------------------- Contas a pagar

  Future<LocalReport> _payables(DateTime a, DateTime b) async {
    final list =
        (await api.openOccurrences())
            .where((o) => _in(o.date('dueDate'), a, b))
            .toList()
          ..sort((x, y) => x.str('dueDate').compareTo(y.str('dueDate')));
    double value(Json o) {
      for (final k in ['amount', 'expectedAmount', 'estimatedAmount']) {
        if (o[k] != null) return o.amount(k);
      }
      return 0;
    }

    String status(Json o) => switch (o.str('status')) {
      'VENCIDA' => 'Vencida',
      'A_VENCER' => 'A vencer',
      'PAGA' => 'Paga',
      _ => 'Pendente',
    };
    final byStatus = <String, double>{}, byPayee = <String, double>{};
    for (final o in list) {
      byStatus[status(o)] = (byStatus[status(o)] ?? 0) + value(o);
      final p = o.str('payee', o.str('description', '—'));
      byPayee[p] = (byPayee[p] ?? 0) + value(o);
    }
    final total = list.fold(0.0, (s, o) => s + value(o));
    final overdue = list
        .where((o) => o.str('status') == 'VENCIDA')
        .fold(0.0, (s, o) => s + value(o));
    return LocalReport(
      stats: [
        ReportStat(label: 'Contas', value: list.length.toDouble()),
        ReportStat(
          label: 'A pagar',
          value: total,
          format: StatFormat.money,
          upIsGood: false,
        ),
        ReportStat(
          label: 'Vencidas',
          value: overdue,
          format: StatFormat.money,
          upIsGood: false,
        ),
      ],
      groups: [
        ReportTable(
          title: 'Por estado',
          columns: const [
            ReportColumn('Estado'),
            ReportColumn('Valor (AOA)', numeric: true),
          ],
          rows: _rank(byStatus, money: true),
        ),
        ReportTable(
          title: 'Por credor',
          columns: const [
            ReportColumn('Credor'),
            ReportColumn('Valor (AOA)', numeric: true),
          ],
          rows: _rank(byPayee, money: true),
        ),
      ],
      details: ReportTable(
        title: 'Vencimentos',
        columns: const [
          ReportColumn('Vencimento'),
          ReportColumn('Credor'),
          ReportColumn('Estado'),
          ReportColumn('Valor (AOA)', numeric: true),
        ],
        rows: [
          for (final o in list.take(_detailLimit))
            [
              _d(o.date('dueDate')),
              o.str('payee', o.str('description', '—')),
              status(o),
              _m(value(o)),
            ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------- Clientes

  Future<LocalReport> _clients(DateTime a, DateTime b, DateTime pa) async {
    final all = await api.local.all(GestaoApi.client_);
    final fresh = all.where((c) => _in(c.date('createdAt'), a, b)).toList()
      ..sort((x, y) => y.str('createdAt').compareTo(x.str('createdAt')));
    final before = all.where((c) => _in(c.date('createdAt'), pa, a)).length;
    final active = all.where((c) => c.str('status') == 'ATIVO').length;

    final served = <String, double>{};
    final names = {for (final c in all) c.str('id'): c.str('name')};
    for (final d in await api.local.all(GestaoApi.delivery_)) {
      final at = d.date('rescheduledFor') ?? d.date('scheduledFor');
      if (!_in(at, a, b) || !_done.contains(d.str('status'))) continue;
      final name = names[d.str('clientId')] ?? d.str('clientName', '—');
      served[name] = (served[name] ?? 0) + 1;
    }
    final byBlock = <String, double>{};
    for (final c in all) {
      if (c.str('status') == 'INATIVO') continue;
      final q = 'Quadra ${c.str('block', '—')}';
      byBlock[q] = (byBlock[q] ?? 0) + 1;
    }
    String type(Json c) => switch (c.str('customerType')) {
      'SUBSCRITO' => 'Subscrito',
      'ANONIMO' || 'INDEPENDENTE' => 'Anônimo',
      _ => '—',
    };
    return LocalReport(
      stats: [
        ReportStat(
          label: 'Novos clientes',
          value: fresh.length.toDouble(),
          previous: before.toDouble(),
        ),
        ReportStat(label: 'Clientes ativos', value: active.toDouble()),
        ReportStat(label: 'Total de clientes', value: all.length.toDouble()),
        ReportStat(label: 'Clientes servidos', value: served.length.toDouble()),
      ],
      groups: [
        ReportTable(
          title: 'Clientes por quadra',
          columns: const [
            ReportColumn('Quadra'),
            ReportColumn('Clientes', numeric: true),
          ],
          rows: _rank(byBlock),
        ),
        ReportTable(
          title: 'Maiores clientes',
          columns: const [
            ReportColumn('Cliente'),
            ReportColumn('Entregas', numeric: true),
          ],
          rows: _rank(served).take(10).toList(),
        ),
      ],
      details: ReportTable(
        title: 'Novos clientes',
        columns: const [
          ReportColumn('Registo'),
          ReportColumn('Nome'),
          ReportColumn('Telefone'),
          ReportColumn('Quadra'),
          ReportColumn('Tipo'),
        ],
        rows: [
          for (final c in fresh.take(_detailLimit))
            [
              _d(c.date('createdAt')),
              c.str('name'),
              c.str('phone'),
              c.str('block', '—'),
              type(c),
            ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------ Garrafões

  Future<LocalReport> _bottles() async {
    final all =
        (await api.local.all(GestaoApi.bottle_))
            .where((b) => b['active'] != false)
            .toList()
          ..sort((x, y) => x.str('code').compareTo(y.str('code')));
    String holder(String t) => switch (t) {
      'ARMAZEM' => 'Armazém',
      'CLIENTE' => 'Clientes',
      'ENTREGADOR' => 'Entregadores',
      _ => t.isEmpty ? '—' : t,
    };
    String state(String s) => switch (s) {
      'CHEIO' => 'Cheio',
      'VAZIO' => 'Vazio',
      'DANIFICADO' => 'Danificado',
      _ => s.isEmpty ? '—' : s,
    };
    final byHolder = <String, double>{}, byState = <String, double>{};
    for (final b in all) {
      final h = holder(b.str('holderType')), s = state(b.str('physicalState'));
      byHolder[h] = (byHolder[h] ?? 0) + 1;
      byState[s] = (byState[s] ?? 0) + 1;
    }
    double count(String t) => byHolder[holder(t)] ?? 0;
    return LocalReport(
      stats: [
        ReportStat(label: 'Garrafões', value: all.length.toDouble()),
        ReportStat(label: 'No armazém', value: count('ARMAZEM')),
        ReportStat(label: 'Com clientes', value: count('CLIENTE')),
        ReportStat(label: 'Com entregadores', value: count('ENTREGADOR')),
      ],
      groups: [
        ReportTable(
          title: 'Onde estão',
          columns: const [
            ReportColumn('Local'),
            ReportColumn('Garrafões', numeric: true),
          ],
          rows: _rank(byHolder),
        ),
        ReportTable(
          title: 'Estado',
          columns: const [
            ReportColumn('Estado'),
            ReportColumn('Garrafões', numeric: true),
          ],
          rows: _rank(byState),
        ),
      ],
      details: ReportTable(
        title: 'Garrafões',
        columns: const [
          ReportColumn('Código'),
          ReportColumn('Local'),
          ReportColumn('Estado'),
        ],
        rows: [
          for (final b in all.take(_detailLimit))
            [
              b.str('code'),
              holder(b.str('holderType')),
              state(b.str('physicalState')),
            ],
        ],
      ),
    );
  }
}
