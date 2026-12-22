import '../../core/utils/formats.dart';
import '../local/app_database.dart';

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

/// Relatórios calculados na base local (offline-first). [from] e [to] são
/// dias de calendário em Luanda, ambos incluídos.
class ReportsRepository {
  ReportsRepository({required this.database});

  final AppDatabase database;

  static const _done = "('CONCLUIDA', 'PARCIAL')";
  static const _detailLimit = 300;

  Future<LocalReport> build(
    ReportKind kind, {
    required DateTime from,
    required DateTime to,
  }) {
    final start = _utc(from);
    final end = _utc(to).add(const Duration(days: 1));
    final length = end.difference(start);
    final prevStart = start.subtract(length);
    final range = _Range(start, end, prevStart, start);
    return switch (kind) {
      ReportKind.deliveries => _deliveries(range),
      ReportKind.financial => _financial(range),
      ReportKind.payables => _payables(range),
      ReportKind.clients => _clients(range),
      ReportKind.bottles => _bottles(),
    };
  }

  /// Meia-noite de Luanda do dia de [day], em UTC.
  static DateTime _utc(DateTime day) => DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).subtract(const Duration(hours: 1));

  static String _iso(DateTime d) => d.toIso8601String();
  static double _num(Object? v) => (v as num?)?.toDouble() ?? 0;
  static int _int(Object? v) => (v as num?)?.toInt() ?? 0;
  static String _money(Object? v) => Formats.money(_num(v), withSymbol: false);
  static String _pct(double part, double total) =>
      total == 0 ? '—' : Formats.percent(part / total * 100);
  static String _date(Object? v) =>
      Formats.date(DateTime.tryParse(v?.toString() ?? ''));
  static String _text(Object? v) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? '—' : s;
  }

  // ------------------------------------------------------------ Entregas

  Future<LocalReport> _deliveries(_Range r) async {
    final db = database.db;
    Future<Map<String, Object?>> totals(DateTime a, DateTime b) async =>
        (await db.rawQuery(
          'SELECT COUNT(*) AS total, '
          'SUM(CASE WHEN status IN $_done THEN 1 ELSE 0 END) AS done, '
          "SUM(CASE WHEN status = 'FALHADA' THEN 1 ELSE 0 END) AS failed, "
          'COALESCE(SUM(bottles_delivered), 0) AS bottles, '
          'COALESCE(SUM(amount_collected), 0) AS collected '
          "FROM deliveries WHERE status != 'CANCELADA' "
          'AND scheduled_at >= ? AND scheduled_at < ?',
          [_iso(a), _iso(b)],
        )).first;

    final now = await totals(r.start, r.end);
    final prev = await totals(r.prevStart, r.prevEnd);

    Future<List<List<String>>> grouped(String key) async {
      final rows = await db.rawQuery(
        'SELECT $key AS name, COUNT(*) AS total, '
        'SUM(CASE WHEN d.status IN $_done THEN 1 ELSE 0 END) AS done, '
        "SUM(CASE WHEN d.status = 'FALHADA' THEN 1 ELSE 0 END) AS failed, "
        'COALESCE(SUM(d.bottles_delivered), 0) AS bottles, '
        'COALESCE(SUM(d.amount_collected), 0) AS collected '
        'FROM deliveries d LEFT JOIN clients c ON c.id = d.client_id '
        "WHERE d.status != 'CANCELADA' "
        'AND d.scheduled_at >= ? AND d.scheduled_at < ? '
        'GROUP BY name ORDER BY done DESC',
        [_iso(r.start), _iso(r.end)],
      );
      return [
        for (final row in rows)
          [
            _text(row['name']),
            '${_int(row['total'])}',
            '${_int(row['done'])}',
            '${_int(row['failed'])}',
            _pct(_num(row['done']), _num(row['total'])),
            Formats.integer(_int(row['bottles'])),
            _money(row['collected']),
          ],
      ];
    }

    const groupColumns = [
      ReportColumn('Entregas', numeric: true),
      ReportColumn('Concluídas', numeric: true),
      ReportColumn('Falhadas', numeric: true),
      ReportColumn('Taxa', numeric: true),
      ReportColumn('Garrafões', numeric: true),
      ReportColumn('Recebido (AOA)', numeric: true),
    ];

    final details = await db.rawQuery(
      'SELECT d.*, c.block AS zone FROM deliveries d '
      'LEFT JOIN clients c ON c.id = d.client_id '
      'WHERE d.scheduled_at >= ? AND d.scheduled_at < ? '
      'ORDER BY d.scheduled_at DESC LIMIT $_detailLimit',
      [_iso(r.start), _iso(r.end)],
    );

    return LocalReport(
      stats: [
        ReportStat(
          label: 'Entregas',
          value: _num(now['total']),
          previous: _num(prev['total']),
        ),
        ReportStat(
          label: 'Concluídas',
          value: _num(now['done']),
          previous: _num(prev['done']),
          note: 'Taxa de ${_pct(_num(now['done']), _num(now['total']))}',
        ),
        ReportStat(
          label: 'Falhadas',
          value: _num(now['failed']),
          previous: _num(prev['failed']),
          upIsGood: false,
        ),
        ReportStat(
          label: 'Garrafões entregues',
          value: _num(now['bottles']),
          previous: _num(prev['bottles']),
        ),
        ReportStat(
          label: 'Recebido',
          value: _num(now['collected']),
          previous: _num(prev['collected']),
          format: StatFormat.money,
        ),
      ],
      groups: [
        ReportTable(
          title: 'Por entregador',
          columns: [const ReportColumn('Entregador'), ...groupColumns],
          rows: await grouped('d.courier_name'),
        ),
        ReportTable(
          title: 'Por quadra',
          columns: [const ReportColumn('Quadra'), ...groupColumns],
          rows: await grouped('c.block'),
        ),
      ],
      details: ReportTable(
        title: 'Entregas do período',
        subtitle: details.length == _detailLimit
            ? 'As $_detailLimit mais recentes'
            : null,
        columns: const [
          ReportColumn('Data'),
          ReportColumn('Código'),
          ReportColumn('Cliente'),
          ReportColumn('Quadra'),
          ReportColumn('Entregador'),
          ReportColumn('Estado'),
          ReportColumn('Garrafões', numeric: true),
          ReportColumn('Valor (AOA)', numeric: true),
        ],
        rows: [
          for (final d in details)
            [
              Formats.dateTime(DateTime.tryParse(d['scheduled_at'].toString())),
              _text(d['code']),
              _text(d['client_name']),
              _text(d['zone']),
              _text(d['courier_name']),
              Formats.statusLabel(d['status']?.toString() ?? ''),
              '${_int(d['bottles_delivered'])}',
              _money(d['amount_collected']),
            ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------- Financeiro

  Future<List<List<String>>> _topClients(_Range r) async {
    final rows = await database.db.rawQuery(
      'SELECT c.name, c.code, COUNT(*) AS deliveries, '
      'COALESCE(SUM(d.bottles_delivered), 0) AS bottles, '
      'COALESCE(SUM(d.amount_collected), 0) AS amount '
      'FROM deliveries d JOIN clients c ON c.id = d.client_id '
      'WHERE d.status IN $_done AND d.scheduled_at >= ? AND d.scheduled_at < ? '
      'GROUP BY d.client_id ORDER BY amount DESC LIMIT 10',
      [_iso(r.start), _iso(r.end)],
    );
    return [
      for (final row in rows)
        [
          _text(row['name']),
          _text(row['code']),
          '${_int(row['deliveries'])}',
          Formats.integer(_int(row['bottles'])),
          _money(row['amount']),
        ],
    ];
  }

  static const _topClientColumns = [
    ReportColumn('Cliente'),
    ReportColumn('Código'),
    ReportColumn('Entregas', numeric: true),
    ReportColumn('Garrafões', numeric: true),
    ReportColumn('Pago (AOA)', numeric: true),
  ];

  Future<LocalReport> _financial(_Range r) async {
    final db = database.db;
    Future<Map<String, Object?>> totals(DateTime a, DateTime b) async =>
        (await db.rawQuery(
          "SELECT COALESCE(SUM(CASE WHEN movement_type = 'ENTRADA' "
          'THEN amount ELSE 0 END), 0) AS income, '
          "COALESCE(SUM(CASE WHEN movement_type = 'SAIDA' "
          'THEN amount ELSE 0 END), 0) AS expense '
          'FROM finance_movements WHERE occurred_at >= ? AND occurred_at < ?',
          [_iso(a), _iso(b)],
        )).first;
    final now = await totals(r.start, r.end);
    final prev = await totals(r.prevStart, r.prevEnd);
    final income = _num(now['income']);
    final expense = _num(now['expense']);
    final prevIncome = _num(prev['income']);
    final prevExpense = _num(prev['expense']);

    Future<List<List<String>>> byCategory(String type, double total) async {
      final rows = await db.rawQuery(
        'SELECT category, COUNT(*) AS n, SUM(amount) AS amount '
        'FROM finance_movements WHERE movement_type = ? '
        'AND occurred_at >= ? AND occurred_at < ? '
        'GROUP BY category ORDER BY amount DESC',
        [type, _iso(r.start), _iso(r.end)],
      );
      return [
        for (final row in rows)
          [
            _text(row['category']),
            '${_int(row['n'])}',
            _money(row['amount']),
            _pct(_num(row['amount']), total),
          ],
      ];
    }

    const categoryColumns = [
      ReportColumn('Categoria'),
      ReportColumn('Movimentos', numeric: true),
      ReportColumn('Valor (AOA)', numeric: true),
      ReportColumn('%', numeric: true),
    ];

    final details = await db.rawQuery(
      'SELECT * FROM finance_movements '
      'WHERE occurred_at >= ? AND occurred_at < ? '
      'ORDER BY occurred_at DESC LIMIT $_detailLimit',
      [_iso(r.start), _iso(r.end)],
    );

    return LocalReport(
      stats: [
        ReportStat(
          label: 'Entradas',
          value: income,
          previous: prevIncome,
          format: StatFormat.money,
        ),
        ReportStat(
          label: 'Saídas',
          value: expense,
          previous: prevExpense,
          format: StatFormat.money,
          upIsGood: false,
        ),
        ReportStat(
          label: 'Resultado',
          value: income - expense,
          previous: prevIncome - prevExpense,
          format: StatFormat.money,
        ),
        ReportStat(
          label: 'Margem',
          value: income == 0 ? 0 : (income - expense) / income * 100,
          previous: prevIncome == 0
              ? null
              : (prevIncome - prevExpense) / prevIncome * 100,
          format: StatFormat.percent,
        ),
      ],
      groups: [
        ReportTable(
          title: 'Saídas por categoria',
          columns: categoryColumns,
          rows: await byCategory('SAIDA', expense),
        ),
        ReportTable(
          title: 'Entradas por categoria',
          columns: categoryColumns,
          rows: await byCategory('ENTRADA', income),
        ),
        ReportTable(
          title: 'Maiores clientes',
          subtitle: 'Os 10 que mais pagaram no período',
          columns: _topClientColumns,
          rows: await _topClients(r),
        ),
      ],
      details: ReportTable(
        title: 'Movimentos do período',
        subtitle: details.length == _detailLimit
            ? 'Os $_detailLimit mais recentes'
            : null,
        columns: const [
          ReportColumn('Data'),
          ReportColumn('Tipo'),
          ReportColumn('Categoria'),
          ReportColumn('Descrição'),
          ReportColumn('Método'),
          ReportColumn('Valor (AOA)', numeric: true),
        ],
        rows: [
          for (final m in details)
            [
              _date(m['occurred_at']),
              m['movement_type'] == 'ENTRADA' ? 'Entrada' : 'Saída',
              _text(m['category']),
              _text(m['description']),
              Formats.statusLabel(m['payment_method']?.toString() ?? ''),
              '${m['movement_type'] == 'ENTRADA' ? '+' : '−'}${_money(m['amount'])}',
            ],
        ],
      ),
    );
  }

  // ------------------------------------------------------ Contas a pagar

  Future<LocalReport> _payables(_Range r) async {
    final db = database.db;
    final nowIso = _iso(DateTime.now().toUtc());
    Future<Map<String, Object?>> totals(
      DateTime a,
      DateTime b,
    ) async => (await db.rawQuery(
      'SELECT COUNT(*) AS n, '
      'COALESCE(SUM(estimated_amount), 0) AS planned, '
      'COALESCE(SUM(paid_amount), 0) AS paid, '
      "COALESCE(SUM(CASE WHEN status NOT IN ('PAGA', 'CANCELADA') "
      'THEN estimated_amount - paid_amount ELSE 0 END), 0) AS open, '
      "COALESCE(SUM(CASE WHEN status NOT IN ('PAGA', 'CANCELADA') "
      'AND due_date < ? THEN estimated_amount - paid_amount ELSE 0 END), 0) '
      'AS overdue '
      "FROM payables WHERE status != 'CANCELADA' "
      'AND due_date >= ? AND due_date < ?',
      [nowIso, _iso(a), _iso(b)],
    )).first;
    final now = await totals(r.start, r.end);
    final prev = await totals(r.prevStart, r.prevEnd);

    final byCategory = await db.rawQuery(
      'SELECT category, COUNT(*) AS n, SUM(estimated_amount) AS planned, '
      'SUM(paid_amount) AS paid FROM payables '
      "WHERE status != 'CANCELADA' AND due_date >= ? AND due_date < ? "
      'GROUP BY category ORDER BY planned DESC',
      [_iso(r.start), _iso(r.end)],
    );
    final details = await db.rawQuery(
      'SELECT * FROM payables WHERE due_date >= ? AND due_date < ? '
      'ORDER BY due_date ASC LIMIT $_detailLimit',
      [_iso(r.start), _iso(r.end)],
    );

    String state(Map<String, Object?> p) {
      final status = p['status']?.toString();
      if (status == 'PAGA') return 'Paga';
      if (status == 'CANCELADA') return 'Cancelada';
      return (p['due_date']?.toString() ?? '').compareTo(nowIso) < 0
          ? 'Vencida'
          : 'Por pagar';
    }

    return LocalReport(
      stats: [
        ReportStat(
          label: 'Previsto',
          value: _num(now['planned']),
          previous: _num(prev['planned']),
          format: StatFormat.money,
          upIsGood: false,
          note: '${_int(now['n'])} contas',
        ),
        ReportStat(
          label: 'Pago',
          value: _num(now['paid']),
          format: StatFormat.money,
        ),
        ReportStat(
          label: 'Por pagar',
          value: _num(now['open']),
          format: StatFormat.money,
          upIsGood: false,
        ),
        ReportStat(
          label: 'Vencido',
          value: _num(now['overdue']),
          format: StatFormat.money,
          upIsGood: false,
        ),
      ],
      groups: [
        ReportTable(
          title: 'Por categoria',
          columns: const [
            ReportColumn('Categoria'),
            ReportColumn('Contas', numeric: true),
            ReportColumn('Previsto (AOA)', numeric: true),
            ReportColumn('Pago (AOA)', numeric: true),
          ],
          rows: [
            for (final row in byCategory)
              [
                _text(row['category']),
                '${_int(row['n'])}',
                _money(row['planned']),
                _money(row['paid']),
              ],
          ],
        ),
      ],
      details: ReportTable(
        title: 'Contas com vencimento no período',
        columns: const [
          ReportColumn('Vencimento'),
          ReportColumn('Conta'),
          ReportColumn('Beneficiário'),
          ReportColumn('Categoria'),
          ReportColumn('Estado'),
          ReportColumn('Previsto (AOA)', numeric: true),
          ReportColumn('Pago (AOA)', numeric: true),
        ],
        rows: [
          for (final p in details)
            [
              _date(p['due_date']),
              _text(p['name']),
              _text(p['payee']),
              _text(p['category']),
              state(p),
              _money(p['estimated_amount']),
              _money(p['paid_amount']),
            ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------ Clientes

  Future<LocalReport> _clients(_Range r) async {
    final db = database.db;
    Future<int> count(String where, [List<Object?> args = const []]) async =>
        _int(
          (await db.rawQuery(
            'SELECT COUNT(*) AS n FROM clients '
            'WHERE deleted_at IS NULL AND ($where)',
            args,
          )).first['n'],
        );
    Future<int> served(DateTime a, DateTime b) async => _int(
      (await db.rawQuery(
        'SELECT COUNT(DISTINCT client_id) AS n FROM deliveries '
        'WHERE status IN $_done AND scheduled_at >= ? AND scheduled_at < ?',
        [_iso(a), _iso(b)],
      )).first['n'],
    );

    final byZone = await db.rawQuery(
      'SELECT block AS zone, COUNT(*) AS total, '
      "SUM(CASE WHEN status = 'ATIVO' THEN 1 ELSE 0 END) AS active, "
      'SUM(CASE WHEN created_at >= ? AND created_at < ? THEN 1 ELSE 0 END) '
      'AS fresh FROM clients WHERE deleted_at IS NULL '
      'GROUP BY block ORDER BY total DESC',
      [_iso(r.start), _iso(r.end)],
    );
    final details = await db.rawQuery(
      'SELECT * FROM clients WHERE deleted_at IS NULL '
      'AND created_at >= ? AND created_at < ? '
      'ORDER BY created_at DESC LIMIT $_detailLimit',
      [_iso(r.start), _iso(r.end)],
    );

    return LocalReport(
      stats: [
        ReportStat(
          label: 'Clientes ativos',
          value: (await count("status = 'ATIVO'")).toDouble(),
          note: '${await count('1 = 1')} no total',
        ),
        ReportStat(
          label: 'Novos no período',
          value: (await count('created_at >= ? AND created_at < ?', [
            _iso(r.start),
            _iso(r.end),
          ])).toDouble(),
          previous: (await count('created_at >= ? AND created_at < ?', [
            _iso(r.prevStart),
            _iso(r.prevEnd),
          ])).toDouble(),
        ),
        ReportStat(
          label: 'Servidos no período',
          value: (await served(r.start, r.end)).toDouble(),
          previous: (await served(r.prevStart, r.prevEnd)).toDouble(),
          note: 'Com pelo menos uma entrega concluída',
        ),
        ReportStat(
          label: 'Inativos',
          value: (await count("status = 'INATIVO'")).toDouble(),
          upIsGood: false,
        ),
      ],
      groups: [
        ReportTable(
          title: 'Maiores clientes',
          subtitle: 'Os 10 que mais pagaram no período',
          columns: _topClientColumns,
          rows: await _topClients(r),
        ),
        ReportTable(
          title: 'Por quadra',
          columns: const [
            ReportColumn('Quadra'),
            ReportColumn('Clientes', numeric: true),
            ReportColumn('Ativos', numeric: true),
            ReportColumn('Novos no período', numeric: true),
          ],
          rows: [
            for (final row in byZone)
              [
                _text(row['zone']),
                '${_int(row['total'])}',
                '${_int(row['active'])}',
                '${_int(row['fresh'])}',
              ],
          ],
        ),
      ],
      details: ReportTable(
        title: 'Clientes registados no período',
        columns: const [
          ReportColumn('Registado'),
          ReportColumn('Código'),
          ReportColumn('Nome'),
          ReportColumn('Telefone'),
          ReportColumn('Quadra'),
          ReportColumn('Estado'),
        ],
        rows: [
          for (final c in details)
            [
              _date(c['created_at']),
              _text(c['code']),
              _text(c['name']),
              _text(c['phone']),
              _text(c['block']),
              Formats.statusLabel(c['status']?.toString() ?? ''),
            ],
        ],
      ),
    );
  }

  // ----------------------------------------------------------- Garrafões

  Future<LocalReport> _bottles() async {
    final db = database.db;
    final byHolder = {
      for (final row in await db.rawQuery(
        'SELECT holder_type, COALESCE(SUM(full_count), 0) AS full, '
        'COALESCE(SUM(empty_count), 0) AS empty, '
        'COALESCE(SUM(damaged_count), 0) AS damaged '
        'FROM bottle_balances GROUP BY holder_type',
      ))
        row['holder_type']: row,
    };
    double get(String holder, String key) => _num(byHolder[holder]?[key]);
    final damaged = byHolder.values.fold<double>(
      0,
      (s, row) => s + _num(row['damaged']),
    );

    final couriers = await db.rawQuery(
      "SELECT * FROM bottle_balances WHERE holder_type = 'ENTREGADOR' "
      'ORDER BY holder_name',
    );
    final clients = await db.rawQuery(
      'SELECT b.*, c.code FROM bottle_balances b '
      'LEFT JOIN clients c ON c.id = b.holder_id '
      "WHERE b.holder_type = 'CLIENTE' "
      'ORDER BY b.full_count + b.empty_count DESC LIMIT 10',
    );
    final movements = await db.rawQuery(
      'SELECT * FROM bottle_movements ORDER BY occurred_at DESC '
      'LIMIT $_detailLimit',
    );

    return LocalReport(
      stats: [
        ReportStat(label: 'Cheios em armazém', value: get('ARMAZEM', 'full')),
        ReportStat(label: 'Vazios em armazém', value: get('ARMAZEM', 'empty')),
        ReportStat(
          label: 'Com clientes',
          value: get('CLIENTE', 'full') + get('CLIENTE', 'empty'),
        ),
        ReportStat(
          label: 'Com entregadores',
          value: get('ENTREGADOR', 'full') + get('ENTREGADOR', 'empty'),
        ),
        ReportStat(label: 'Danificados', value: damaged, upIsGood: false),
      ],
      groups: [
        ReportTable(
          title: 'Por entregador',
          columns: const [
            ReportColumn('Entregador'),
            ReportColumn('Cheios', numeric: true),
            ReportColumn('Vazios', numeric: true),
            ReportColumn('Danificados', numeric: true),
          ],
          rows: [
            for (final row in couriers)
              [
                _text(row['holder_name']),
                '${_int(row['full_count'])}',
                '${_int(row['empty_count'])}',
                '${_int(row['damaged_count'])}',
              ],
          ],
        ),
        ReportTable(
          title: 'Clientes com mais garrafões',
          columns: const [
            ReportColumn('Cliente'),
            ReportColumn('Código'),
            ReportColumn('Garrafões', numeric: true),
            ReportColumn('Último movimento'),
          ],
          rows: [
            for (final row in clients)
              [
                _text(row['holder_name']),
                _text(row['code']),
                '${_int(row['full_count']) + _int(row['empty_count'])}',
                _date(row['updated_at']),
              ],
          ],
        ),
      ],
      details: ReportTable(
        title: 'Movimentos de garrafões',
        subtitle: 'Os $_detailLimit mais recentes',
        columns: const [
          ReportColumn('Data'),
          ReportColumn('Quantidade', numeric: true),
          ReportColumn('Estado'),
          ReportColumn('De'),
          ReportColumn('Para'),
        ],
        rows: [
          for (final m in movements)
            [
              Formats.dateTime(DateTime.tryParse(m['occurred_at'].toString())),
              '${_int(m['quantity'])}',
              Formats.statusLabel(m['state']?.toString() ?? ''),
              _text(m['from_holder_name']),
              _text(m['to_holder_name']),
            ],
        ],
      ),
    );
  }
}

class _Range {
  const _Range(this.start, this.end, this.prevStart, this.prevEnd);

  final DateTime start;
  final DateTime end;
  final DateTime prevStart;
  final DateTime prevEnd;
}
