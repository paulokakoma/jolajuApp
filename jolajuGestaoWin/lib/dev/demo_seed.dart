import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../data/local/app_database.dart';

/// Preenche a base local com um ano de operação fictícia, para ver como os
/// ecrãs ficam com dados reais em volume. Só para desenvolvimento.
///
/// - Apaga os dados operacionais (clientes, encomendas, entregas, garrafões,
///   financeiro, contas a pagar, WhatsApp e a fila de sincronização) depois de
///   copiar a base para `<ficheiro>.antes-demo.bak`.
/// - Mantém a conta do gestor e as configurações.
/// - Todos os registos ficam como já sincronizados (`ACEITE`) e a fila fica
///   vazia: nada disto é enviado ao servidor.
class DemoSeeder {
  DemoSeeder(this.database, {DateTime? now, int seed = 42})
    : _now = (now ?? DateTime.now()).toUtc(),
      _rnd = Random(seed);

  final AppDatabase database;
  final DateTime _now;
  final Random _rnd;

  static const String settingsKey = 'demo.seed_version';
  static const String version = '1';

  static const double _price = 1500;
  static const String _synced = 'ACEITE';
  static const Duration _luanda = Duration(hours: 1);

  /// Quadras da Centralidade da Caála (a única área servida).
  static final _zones = [for (var q = 1; q <= 30; q++) '$q'];

  static const _couriers = [
    ('demo-courier-1', 'adao.manuel', 'Adão Manuel'),
    ('demo-courier-2', 'joana.kiala', 'Joana Kiala'),
    ('demo-courier-3', 'celestino.paulo', 'Celestino Paulo'),
    ('demo-courier-4', 'mario.sebastiao', 'Mário Sebastião'),
  ];

  static const _firstNames = [
    'Maria',
    'João',
    'Ana',
    'Pedro',
    'Isabel',
    'Manuel',
    'Teresa',
    'António',
    'Luísa',
    'Francisco',
    'Rosa',
    'Paulo',
    'Helena',
    'José',
    'Catarina',
    'Domingos',
    'Esperança',
    'Fernando',
    'Graça',
    'Bernardo',
    'Lurdes',
    'Adelino',
    'Conceição',
    'Mateus',
    'Filomena',
    'Agostinho',
    'Joana',
    'Rui',
    'Madalena',
    'Simão',
  ];

  static const _lastNames = [
    'Domingos',
    'Neto',
    'Kiala',
    'Sebastião',
    'Manuel',
    'Paulo',
    'Fernandes',
    'Costa',
    'Lopes',
    'Miguel',
    'Cardoso',
    'Tavares',
    'Mendes',
    'Bento',
    'Quissanga',
    'Mateus',
    'Cassoma',
    'Gaspar',
    'Pinto',
    'Vunge',
  ];

  /// Clientes institucionais: encomendas grandes e frequentes.
  static const _institutions = [
    'Restaurante Kifuta',
    'Escola Kitoko',
    'Clínica Bem-Estar',
    'Hotel Baía Azul',
    'Escritórios Mutamba',
    'Colégio Esperança',
    'Ginásio Força Total',
    'Pastelaria Doce Lar',
  ];

  // -------------------------------------------------------------- Datas

  /// Meia-noite de Luanda do dia [day] (UTC deslocado) como instante UTC.
  DateTime _luandaMidnight(DateTime luandaDay) => DateTime.utc(
    luandaDay.year,
    luandaDay.month,
    luandaDay.day,
  ).subtract(_luanda);

  DateTime get _todayLuanda {
    final l = _now.add(_luanda);
    return DateTime.utc(l.year, l.month, l.day);
  }

  String _iso(DateTime utc) => utc.toUtc().toIso8601String();

  int _between(int min, int max) => min + _rnd.nextInt(max - min + 1);

  T _pick<T>(List<T> list) => list[_rnd.nextInt(list.length)];

  // ------------------------------------------------------------- Seed

  Future<SeedSummary> run() async {
    await _backup();
    final db = database.db;

    final clients = _buildClients();
    final ops = _buildOperations(clients);
    final finance = _buildFinance(ops);

    await db.transaction((txn) async {
      for (final table in const [
        'whatsapp_messages',
        'conversations',
        'finance_movements',
        'payables',
        'remote_payables',
        'finance_categories',
        'bottle_movements',
        'bottle_balances',
        'deliveries',
        'orders',
        'clients',
        'outbox',
      ]) {
        await txn.delete(table);
      }
      await txn.delete('users', where: "roles_json LIKE '%COURIER%'");

      Future<void> insertAll(
        String table,
        List<Map<String, Object?>> rows,
      ) async {
        const chunk = 500;
        for (var i = 0; i < rows.length; i += chunk) {
          final batch = txn.batch();
          for (final row in rows.skip(i).take(chunk)) {
            batch.insert(
              table,
              row,
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
          await batch.commit(noResult: true);
        }
      }

      await insertAll('users', _buildCouriers());
      await insertAll('clients', [for (final c in clients) c.row]);
      await insertAll('orders', ops.orders);
      await insertAll('deliveries', ops.deliveries);
      await insertAll('finance_categories', _buildCategories());
      await insertAll('finance_movements', finance.movements);
      await insertAll('payables', finance.payables);
      await insertAll('bottle_balances', _buildBalances(clients, ops));
      await insertAll('bottle_movements', _buildBottleMovements());
      final whatsapp = _buildWhatsApp(clients);
      await insertAll('conversations', whatsapp.conversations);
      await insertAll('whatsapp_messages', whatsapp.messages);

      await txn.insert('app_settings', {
        'key': settingsKey,
        'value': version,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });

    return SeedSummary(
      clients: clients.length,
      orders: ops.orders.length,
      deliveries: ops.deliveries.length,
      movements: finance.movements.length,
      payables: finance.payables.length,
    );
  }

  Future<void> _backup() async {
    final path = database.db.path;
    if (path == inMemoryDatabasePath) return;
    final file = File(path);
    if (!await file.exists()) return;
    final backup = File('$path.antes-demo.bak');
    if (await backup.exists()) return; // Mantém a cópia da primeira vez.
    await file.copy(backup.path);
  }

  // ---------------------------------------------------------- Clientes

  List<_Client> _buildClients() {
    final clients = <_Client>[];
    final usedPhones = <String>{};
    final start = _todayLuanda.subtract(const Duration(days: 364));

    String phone() {
      while (true) {
        final prefix = _pick(const [
          '923',
          '924',
          '925',
          '926',
          '927',
          '931',
          '932',
          '933',
          '934',
          '941',
          '942',
          '943',
          '944',
          '946',
          '947',
          '948',
          '949',
          '991',
          '992',
          '993',
          '994',
          '995',
          '996',
          '997',
        ]);
        final number = '$prefix${_between(100000, 999999)}';
        if (usedPhones.add(number)) return number;
      }
    }

    void add({
      required String name,
      required bool institution,
      required DateTime createdLuanda,
      String status = 'ATIVO',
    }) {
      final index = clients.length + 1;
      final number = phone();
      final zone = _pick(_zones);
      final created = _luandaMidnight(createdLuanda)
          .add(Duration(hours: _between(8, 17), minutes: _between(0, 59)));
      final residence = institution
          ? 'PREDIO'
          : _pick(const ['CASA', 'CASA', 'DUPLEX', 'PREDIO', 'PREDIO']);
      clients.add(
        _Client(
          id: 'demo-client-$index',
          code: 'CLI-${index.toString().padLeft(6, '0')}',
          name: name,
          zone: zone,
          institution: institution,
          createdAt: created,
          active: status == 'ATIVO',
          row: {
            'id': 'demo-client-$index',
            'code': 'CLI-${index.toString().padLeft(6, '0')}',
            'name': name,
            'phone': '+244$number',
            'phone_raw': number,
            'block': zone,
            'residence_type': residence,
            // Prédio: número do prédio; moradia/duplex: número da casa.
            'building': residence == 'PREDIO'
                ? _between(1, 24).toString().padLeft(2, '0')
                : '${_between(1, 80)}',
            'apartment': residence == 'PREDIO'
                ? '${_between(1, 6)}0${_between(1, 4)}'
                : null,
            'location_reference': _pick(const [
              'Perto da paragem de táxi',
              'Ao lado da farmácia',
              'Rua da escola primária',
              'Em frente ao mercado',
              'Junto à bomba de combustível',
              'Atrás da igreja',
              'Portão azul',
            ]),
            'notes': null,
            'status': status,
            'source': _pick(const [
              'PORTA_A_PORTA',
              'WINDOWS',
              'WHATSAPP',
              'ANDROID_GESTAO',
            ]),
            'campaign_id': null,
            'registered_by': 'admin',
            'consent_operational': 1,
            'consent_marketing': _rnd.nextBool() ? 1 : 0,
            'consent_version': 'v1',
            'inactive_at': status == 'INATIVO'
                ? _iso(created.add(Duration(days: _between(60, 200))))
                : null,
            'created_at': _iso(created),
            'updated_at': _iso(created),
            'sync_status': _synced,
          },
        ),
      );
    }

    // Institucionais desde o início.
    for (final name in _institutions) {
      add(
        name: name,
        institution: true,
        createdLuanda: start.add(Duration(days: _between(0, 60))),
      );
    }
    // Particulares: a base cresce ao longo do ano.
    for (var i = 0; i < 230; i++) {
      final t = pow(_rnd.nextDouble(), 0.8).toDouble();
      final day = start.add(Duration(days: (t * 362).floor()));
      final roll = _rnd.nextDouble();
      add(
        name: '${_pick(_firstNames)} ${_pick(_lastNames)}',
        institution: false,
        createdLuanda: day,
        status: roll < 0.05
            ? 'INATIVO'
            : roll < 0.08
            ? 'PROSPECTO'
            : 'ATIVO',
      );
    }
    // Dois clientes novos hoje.
    for (var i = 0; i < 2; i++) {
      add(
        name: '${_pick(_firstNames)} ${_pick(_lastNames)}',
        institution: false,
        createdLuanda: _todayLuanda,
      );
    }
    return clients;
  }

  List<Map<String, Object?>> _buildCouriers() => [
    for (final (id, username, name) in _couriers)
      {
        'id': id,
        'username': username,
        'email': null,
        'full_name': name,
        'roles_json': jsonEncode(['COURIER']),
        'cached_at': _iso(_now),
        'offline_enabled': 0,
        'status': 'ACTIVE',
      },
  ];

  // ------------------------------------------------ Encomendas e entregas

  _Operations _buildOperations(List<_Client> clients) {
    final orders = <Map<String, Object?>>[];
    final deliveries = <Map<String, Object?>>[];
    final completed = <_Completed>[];
    final lastDelivery = <String, DateTime>{};
    final start = _todayLuanda.subtract(const Duration(days: 364));
    final tomorrow = _todayLuanda.add(const Duration(days: 1));
    var seq = 0;

    for (
      var day = start;
      !day.isAfter(tomorrow);
      day = day.add(const Duration(days: 1))
    ) {
      final isToday = day == _todayLuanda;
      final isTomorrow = day == tomorrow;
      final progress = day.difference(start).inDays / 365;
      final weekday = day.weekday;
      final weekFactor = weekday == DateTime.sunday
          ? 0.35
          : weekday == DateTime.saturday
          ? 0.75
          : 1.0;
      final base = 18 + 34 * progress;
      final count = isToday
          ? 52
          : isTomorrow
          ? 46
          : max(
              4,
              (base * weekFactor * (0.85 + _rnd.nextDouble() * 0.3)).round(),
            );

      final eligible = clients
          .where(
            (c) =>
                c.active &&
                !c.createdAt.isAfter(
                  _luandaMidnight(day).add(const Duration(hours: 23)),
                ),
          )
          .toList();
      if (eligible.isEmpty) continue;

      for (var i = 0; i < count; i++) {
        seq++;
        // Institucionais entram em ~15% das entregas.
        final client = _rnd.nextDouble() < 0.15
            ? _pick(
                eligible.where((c) => c.institution).toList()
                  ..addAll(eligible.take(1)),
              )
            : _pick(eligible);
        final bottles = client.institution ? _between(6, 20) : _between(1, 3);
        final empties = max(0, bottles - (_rnd.nextDouble() < 0.2 ? 1 : 0));
        final total = bottles * _price;
        final courier =
            _couriers[(seq + client.zone.length) % _couriers.length];
        final scheduled = _luandaMidnight(day)
            .add(Duration(hours: 8, minutes: 15 * _between(0, 36)));
        final orderCreated = scheduled.subtract(
          Duration(hours: _between(2, 20), minutes: _between(0, 59)),
        );
        final orderId = 'demo-order-$seq';
        final deliveryId = 'demo-delivery-$seq';

        // Estado da entrega conforme o dia e a hora.
        String status;
        if (isTomorrow) {
          status = 'AGENDADA';
        } else if (isToday) {
          final minutesAgo = _now.difference(scheduled).inMinutes;
          final roll = _rnd.nextDouble();
          if (minutesAgo > 45) {
            status = roll < 0.84
                ? 'CONCLUIDA'
                : roll < 0.89
                ? 'FALHADA'
                : roll < 0.93
                ? 'EM_ROTA'
                : 'AGENDADA'; // atrasada
          } else if (minutesAgo > -60) {
            status = roll < 0.5 ? 'EM_ROTA' : 'AGENDADA';
          } else {
            status = 'AGENDADA';
          }
        } else {
          final roll = _rnd.nextDouble();
          status = roll < 0.93
              ? 'CONCLUIDA'
              : roll < 0.96
              ? 'FALHADA'
              : roll < 0.98
              ? 'PARCIAL'
              : 'CANCELADA';
        }

        final done = status == 'CONCLUIDA' || status == 'PARCIAL';
        final completedAt = done
            ? scheduled.add(Duration(minutes: _between(5, 55)))
            : null;
        // A hora de conclusão de hoje nunca fica no futuro.
        final safeCompleted = completedAt != null && completedAt.isAfter(_now)
            ? _now.subtract(Duration(minutes: _between(1, 20)))
            : completedAt;
        final delivered = status == 'PARCIAL'
            ? (bottles / 2).ceil()
            : (done ? bottles : 0);
        final collected = done ? min(empties, delivered) : 0;
        final collectedAmount = status == 'PARCIAL'
            ? delivered * _price
            : (done ? total : 0.0);

        final orderStatus = switch (status) {
          'CONCLUIDA' || 'PARCIAL' => 'CONCLUIDA',
          'FALHADA' || 'CANCELADA' => 'CANCELADA',
          'EM_ROTA' => 'EM_ENTREGA',
          _ => isTomorrow && _rnd.nextDouble() < 0.12 ? 'NOVA' : 'CONFIRMADA',
        };
        final updated =
            safeCompleted ?? (isToday || isTomorrow ? _now : scheduled);

        orders.add({
          'id': orderId,
          'code': 'ENC-${seq.toString().padLeft(6, '0')}',
          'client_id': client.id,
          'client_name': client.name,
          'client_phone': client.row['phone'],
          'status': orderStatus,
          'description':
              '$bottles garrafão${bottles == 1 ? '' : 'ões'} de 18,9 L',
          'bottles_full': bottles,
          'bottles_empty': empties,
          'total_amount': total,
          'notes': null,
          'delivery_id': deliveryId,
          'created_at': _iso(orderCreated),
          'updated_at': _iso(updated),
          'sync_status': _synced,
        });
        deliveries.add({
          'id': deliveryId,
          'code': 'ENT-${seq.toString().padLeft(6, '0')}',
          'order_id': orderId,
          'client_id': client.id,
          'client_name': client.name,
          'client_phone': client.row['phone'],
          'courier_name': courier.$3,
          'courier_id': courier.$1,
          'status': status,
          'scheduled_at': _iso(scheduled),
          'completed_at': safeCompleted == null ? null : _iso(safeCompleted),
          'bottles_delivered': delivered,
          'bottles_collected': collected,
          'amount_collected': collectedAmount,
          'notes': status == 'FALHADA'
              ? _pick(const [
                  'Cliente ausente',
                  'Morada não encontrada',
                  'Cliente pediu para remarcar',
                ])
              : null,
          'created_at': _iso(orderCreated),
          'updated_at': _iso(updated),
          'sync_status': _synced,
        });

        if (done && safeCompleted != null) {
          completed.add(
            _Completed(
              clientId: client.id,
              orderId: orderId,
              clientName: client.name,
              amount: collectedAmount,
              at: safeCompleted,
            ),
          );
          final previous = lastDelivery[client.id];
          if (previous == null || safeCompleted.isAfter(previous)) {
            lastDelivery[client.id] = safeCompleted;
          }
        }
      }
    }

    // Algumas encomendas por confirmar sem entrega agendada ainda.
    for (var i = 0; i < 4; i++) {
      seq++;
      final client = _pick(clients.where((c) => c.active).toList());
      final bottles = client.institution ? _between(8, 16) : _between(2, 4);
      orders.add({
        'id': 'demo-order-$seq',
        'code': 'ENC-${seq.toString().padLeft(6, '0')}',
        'client_id': client.id,
        'client_name': client.name,
        'client_phone': client.row['phone'],
        'status': 'NOVA',
        'description': '$bottles garrafões de 18,9 L',
        'bottles_full': bottles,
        'bottles_empty': bottles,
        'total_amount': bottles * _price,
        'notes': 'Pedido por WhatsApp',
        'delivery_id': null,
        'created_at': _iso(_now.subtract(Duration(minutes: _between(20, 300)))),
        'updated_at': _iso(_now),
        'sync_status': _synced,
      });
    }

    return _Operations(
      orders: orders,
      deliveries: deliveries,
      completed: completed,
      lastDelivery: lastDelivery,
    );
  }

  // --------------------------------------------------------- Financeiro

  List<Map<String, Object?>> _buildCategories() {
    const entries = [
      ('Venda de água', 'ENTRADA'),
      ('Outras entradas', 'ENTRADA'),
      ('Combustível', 'SAIDA'),
      ('Enchimento de água', 'SAIDA'),
      ('Salários', 'SAIDA'),
      ('Renda', 'SAIDA'),
      ('Energia', 'SAIDA'),
      ('Manutenção', 'SAIDA'),
      ('Seguros', 'SAIDA'),
      ('Comunicações', 'SAIDA'),
    ];
    var i = 0;
    return [
      for (final (name, type) in entries)
        {
          'id': 'demo-category-${++i}',
          'name': name,
          'movement_type': type,
          'updated_at': _iso(_now),
        },
    ];
  }

  _Finance _buildFinance(_Operations ops) {
    final movements = <Map<String, Object?>>[];
    final payables = <Map<String, Object?>>[];
    var mov = 0;

    void movement({
      required String type,
      required double amount,
      required DateTime at,
      required String category,
      required String description,
      String? clientId,
      String? orderId,
      String? payableId,
      String? method,
    }) {
      mov++;
      movements.add({
        'id': 'demo-mov-$mov',
        'movement_type': type,
        'amount': amount,
        'occurred_at': _iso(at),
        'category': category,
        'description': description,
        'payment_method':
            method ??
            _pick(const [
              'DINHEIRO',
              'DINHEIRO',
              'MULTICAIXA',
              'TRANSFERENCIA',
            ]),
        'reference': 'MOV-${mov.toString().padLeft(6, '0')}',
        'responsible': 'Administrador',
        'client_id': clientId,
        'order_id': orderId,
        'payable_id': payableId,
        'notes': null,
        'created_offline': 0,
        'sync_status': _synced,
        'created_at': _iso(at),
      });
    }

    // Entradas: uma por entrega concluída.
    for (final c in ops.completed) {
      if (c.amount <= 0) continue;
      movement(
        type: 'ENTRADA',
        amount: c.amount,
        at: c.at,
        category: 'Venda de água',
        description: 'Entrega a ${c.clientName}',
        clientId: c.clientId,
        orderId: c.orderId,
      );
    }

    final start = _todayLuanda.subtract(const Duration(days: 364));
    // Gastos variáveis ao longo do ano.
    for (
      var day = start;
      !day.isAfter(_todayLuanda);
      day = day.add(const Duration(days: 1))
    ) {
      final progress = day.difference(start).inDays / 365;
      final at = _luandaMidnight(day).add(Duration(hours: _between(8, 16)));
      if (at.isAfter(_now)) continue;
      if (day.weekday == DateTime.monday || day.weekday == DateTime.thursday) {
        movement(
          type: 'SAIDA',
          amount: (28000 + 16000 * progress + _between(-3000, 3000))
              .roundToDouble(),
          at: at,
          category: 'Combustível',
          description: 'Combustível da carrinha',
        );
      }
      if (day.weekday == DateTime.wednesday) {
        movement(
          type: 'SAIDA',
          amount: (38000 + 30000 * progress + _between(-4000, 4000))
              .roundToDouble(),
          at: at,
          category: 'Enchimento de água',
          description: 'Enchimento semanal na estação',
        );
      }
      if (day.day == 12 || (day.day == 26 && _rnd.nextBool())) {
        movement(
          type: 'SAIDA',
          amount: _between(12, 45) * 1000.0,
          at: at,
          category: 'Manutenção',
          description: _pick(const [
            'Manutenção da carrinha LD-45-21',
            'Troca de pneus',
            'Reparação da bomba de enchimento',
            'Compra de tampas e selos',
          ]),
        );
      }
    }

    // Contas a pagar mensais: pagas nos meses anteriores; este mês com
    // vencidas, a vencer e pendentes.
    const templates = [
      (
        'renda',
        'Renda do armazém',
        'Imobiliária Luanda Sul',
        'Renda',
        'FIXA',
        150000.0,
        8,
      ),
      ('energia', 'Energia (ENDE)', 'ENDE', 'Energia', 'VARIAVEL', 18500.0, 5),
      (
        'seguro',
        'Seguro da carrinha',
        'ENSA Seguros',
        'Seguros',
        'FIXA',
        10000.0,
        15,
      ),
      (
        'internet',
        'Internet e telefone',
        'Unitel',
        'Comunicações',
        'FIXA',
        15000.0,
        20,
      ),
      (
        'salarios',
        'Salários',
        'Equipa Jolaju',
        'Salários',
        'FIXA',
        420000.0,
        28,
      ),
    ];
    final today = _todayLuanda;
    for (var m = 11; m >= -1; m--) {
      final month = DateTime.utc(today.year, today.month - m);
      for (final (key, name, payee, category, type, amount, dueDay)
          in templates) {
        final dueLuanda = DateTime.utc(month.year, month.month, dueDay);
        final due = _luandaMidnight(dueLuanda).add(const Duration(hours: 12));
        final value = type == 'VARIAVEL'
            ? (amount + _between(-2500, 3500)).roundToDouble()
            : amount;
        final id = 'demo-payable-$key-${month.year}-${month.month}';
        final monthName = _monthNames[month.month - 1];
        final current = m == 0;
        final future = m < 0;
        // Este mês: renda e energia vencidas por pagar; o resto conforme a data.
        final paid =
            !future &&
            (!current ||
                (due.isBefore(_now) && key != 'renda' && key != 'energia'));
        final paidAt = due.subtract(Duration(days: _between(0, 2)));
        if (paid && paidAt.isAfter(_now)) continue;
        payables.add({
          'id': id,
          'name': key == 'salarios' ? 'Salários de $monthName' : name,
          'payee': payee,
          'category': category,
          'payable_type': type,
          'estimated_amount': value,
          'due_date': _iso(due),
          'alert_date': _iso(due.subtract(const Duration(days: 5))),
          'status': paid ? 'PAGA' : 'PENDENTE',
          'paid_amount': paid ? value : 0.0,
          'recurrence': 'MENSAL',
          'notes': null,
          'payable_id': 'demo-template-$key',
          'created_at': _iso(due.subtract(const Duration(days: 25))),
          'sync_status': _synced,
        });
        if (paid) {
          movement(
            type: 'SAIDA',
            amount: value,
            at: paidAt,
            category: category,
            description: key == 'salarios' ? 'Salários de $monthName' : name,
            payableId: id,
            method: 'TRANSFERENCIA',
          );
        }
      }
    }

    return _Finance(movements: movements, payables: payables);
  }

  static const _monthNames = [
    'janeiro',
    'fevereiro',
    'março',
    'abril',
    'maio',
    'junho',
    'julho',
    'agosto',
    'setembro',
    'outubro',
    'novembro',
    'dezembro',
  ];

  // ----------------------------------------------------------- Garrafões

  List<Map<String, Object?>> _buildBalances(
    List<_Client> clients,
    _Operations ops,
  ) {
    final rows = <Map<String, Object?>>[
      {
        'id': 'demo-balance-armazem',
        'holder_type': 'ARMAZEM',
        'holder_id': 'armazem',
        'holder_name': 'Armazém central',
        'full_count': 1480,
        'empty_count': 660,
        'damaged_count': 37,
        'updated_at': _iso(_now.subtract(const Duration(hours: 2))),
      },
    ];
    for (final (id, _, name) in _couriers) {
      rows.add({
        'id': 'demo-balance-$id',
        'holder_type': 'ENTREGADOR',
        'holder_id': id,
        'holder_name': name,
        'full_count': _between(12, 24),
        'empty_count': _between(2, 8),
        'damaged_count': 0,
        'updated_at': _iso(_now.subtract(Duration(minutes: _between(10, 90)))),
      });
    }
    for (final c in clients) {
      final last = ops.lastDelivery[c.id];
      if (last == null) continue;
      final held = c.institution ? _between(8, 18) : _between(1, 4);
      rows.add({
        'id': 'demo-balance-${c.id}',
        'holder_type': 'CLIENTE',
        'holder_id': c.id,
        'holder_name': c.name,
        'full_count': held,
        'empty_count': 0,
        'damaged_count': 0,
        'updated_at': _iso(last),
      });
    }
    return rows;
  }

  List<Map<String, Object?>> _buildBottleMovements() {
    final rows = <Map<String, Object?>>[];
    var n = 0;
    for (var d = 60; d >= 0; d--) {
      final day = _todayLuanda.subtract(Duration(days: d));
      final morning = _luandaMidnight(day)
          .add(const Duration(hours: 7, minutes: 30));
      final evening = _luandaMidnight(day).add(const Duration(hours: 18));
      for (final (_, _, name) in _couriers) {
        if (morning.isBefore(_now)) {
          rows.add(
            _bottleMove(
              ++n,
              _between(10, 22),
              'CHEIO',
              'ARMAZEM',
              'Armazém central',
              'ENTREGADOR',
              name,
              morning,
            ),
          );
        }
        if (evening.isBefore(_now)) {
          rows.add(
            _bottleMove(
              ++n,
              _between(8, 20),
              'VAZIO',
              'ENTREGADOR',
              name,
              'ARMAZEM',
              'Armazém central',
              evening,
            ),
          );
        }
      }
      if (_rnd.nextDouble() < 0.15 && evening.isBefore(_now)) {
        rows.add(
          _bottleMove(
            ++n,
            _between(1, 3),
            'DANIFICADO',
            'ARMAZEM',
            'Armazém central',
            'ARMAZEM',
            'Armazém central',
            evening,
            notes: 'Garrafões rachados na lavagem',
          ),
        );
      }
    }
    return rows;
  }

  Map<String, Object?> _bottleMove(
    int n,
    int quantity,
    String state,
    String fromType,
    String fromName,
    String toType,
    String toName,
    DateTime at, {
    String? notes,
  }) => {
    'id': 'demo-bottle-move-$n',
    'bottle_code': null,
    'quantity': quantity,
    'state': state,
    'from_holder_type': fromType,
    'from_holder_name': fromName,
    'to_holder_type': toType,
    'to_holder_name': toName,
    'occurred_at': _iso(at),
    'notes': notes,
    'sync_status': _synced,
  };

  // ------------------------------------------------------------ WhatsApp

  _WhatsApp _buildWhatsApp(List<_Client> clients) {
    final conversations = <Map<String, Object?>>[];
    final messages = <Map<String, Object?>>[];
    const scripts = [
      [
        'Bom dia, querem entregar 3 garrafões hoje?',
        'Bom dia! Sim, chegamos entre as 14:00 e as 16:00.',
        'Obrigado.',
      ],
      [
        'Boa tarde, qual é o preço do garrafão?',
        'Boa tarde! Cada garrafão de 18,9 L custa 1 500,00 AOA, com entrega.',
      ],
      [
        'O entregador já saiu?',
        'Sim, está a caminho. Chega em cerca de 20 minutos.',
      ],
      [
        'Preciso de 10 garrafões para amanhã cedo.',
        'Registado para amanhã às 08:30.',
        'Perfeito.',
      ],
      [
        'Podem passar a recolher os vazios?',
        'Passamos amanhã na entrega normal.',
      ],
    ];
    var m = 0;
    final pool = clients.where((c) => c.active).toList()..shuffle(_rnd);
    for (var i = 0; i < 14 && i < pool.length; i++) {
      final c = pool[i];
      final script = scripts[i % scripts.length];
      final startAt = _now.subtract(Duration(hours: _between(1, 24 * 20)));
      final unread = i < 3 ? 1 : 0;
      final lastIn = unread == 1;
      final lines = lastIn ? script.take(1).toList() : script;
      DateTime at = startAt;
      for (var j = 0; j < lines.length; j++) {
        at = at.add(Duration(minutes: _between(2, 30)));
        if (at.isAfter(_now)) at = _now.subtract(const Duration(minutes: 1));
        messages.add({
          'id': 'demo-msg-${++m}',
          'conversation_id': 'demo-conv-$i',
          'direction': j.isEven ? 'IN' : 'OUT',
          'body': lines[j],
          'status': j.isEven ? 'ENTREGUE' : 'ENVIADA',
          'wa_message_id': null,
          'sent_at': _iso(at),
          'is_internal_note': 0,
        });
      }
      conversations.add({
        'id': 'demo-conv-$i',
        'contact_name': c.name,
        'phone': c.row['phone'],
        'status': lastIn ? 'NOVA' : (i.isEven ? 'RESOLVIDA' : 'ABERTA'),
        'last_message': lines.last,
        'last_message_at': _iso(at),
        'unread_count': unread,
        'assigned_to': null,
        'client_id': c.id,
        'updated_at': _iso(at),
      });
    }
    return _WhatsApp(conversations: conversations, messages: messages);
  }
}

/// Resumo do que foi gerado.
class SeedSummary {
  const SeedSummary({
    required this.clients,
    required this.orders,
    required this.deliveries,
    required this.movements,
    required this.payables,
  });

  final int clients;
  final int orders;
  final int deliveries;
  final int movements;
  final int payables;

  @override
  String toString() =>
      'Dados de demonstração: $clients clientes, $orders encomendas, '
      '$deliveries entregas, $movements movimentos, $payables contas a pagar.';
}

class _Client {
  const _Client({
    required this.id,
    required this.code,
    required this.name,
    required this.zone,
    required this.institution,
    required this.createdAt,
    required this.active,
    required this.row,
  });

  final String id;
  final String code;
  final String name;
  final String zone;
  final bool institution;
  final DateTime createdAt;
  final bool active;
  final Map<String, Object?> row;
}

class _Completed {
  const _Completed({
    required this.clientId,
    required this.orderId,
    required this.clientName,
    required this.amount,
    required this.at,
  });

  final String clientId;
  final String orderId;
  final String clientName;
  final double amount;
  final DateTime at;
}

class _Operations {
  const _Operations({
    required this.orders,
    required this.deliveries,
    required this.completed,
    required this.lastDelivery,
  });

  final List<Map<String, Object?>> orders;
  final List<Map<String, Object?>> deliveries;
  final List<_Completed> completed;
  final Map<String, DateTime> lastDelivery;
}

class _Finance {
  const _Finance({required this.movements, required this.payables});

  final List<Map<String, Object?>> movements;
  final List<Map<String, Object?>> payables;
}

class _WhatsApp {
  const _WhatsApp({required this.conversations, required this.messages});

  final List<Map<String, Object?>> conversations;
  final List<Map<String, Object?>> messages;
}
