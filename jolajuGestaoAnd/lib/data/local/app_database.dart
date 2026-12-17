import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Base SQLite local (offline-first): cópia dos dados do servidor
/// (`entities`, `snapshots`) e fila de operações por enviar (`outbox`).
class AppDatabase {
  AppDatabase({DatabaseFactory? factory, String? path})
    : _factory = factory,
      _path = path;

  static const String databaseName = 'jolaju_gestao.db';
  static const int schemaVersion = 5;
  static const String _threeDayPlanId = '00000000-0000-4000-9000-000000000002';

  final DatabaseFactory? _factory;
  final String? _path;
  Database? _database;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null) return existing;

    final factory = _factory ?? databaseFactory;
    final dbPath =
        _path ?? p.join(await factory.getDatabasesPath(), databaseName);

    final opened = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await createSchema(db);
          await createLocalStore(db);
        },
        onUpgrade: (db, from, to) async {
          if (from < 2) await createLocalStore(db);
          // O WhatsApp foi substituído por SMS: as tabelas antigas saem.
          if (from < 3) {
            await db.execute('DROP TABLE IF EXISTS whatsapp_messages');
            await db.execute('DROP TABLE IF EXISTS whatsapp_conversations');
          }
          if (from < 4) await _migrateThreeDayPlanPrice(db);
          if (from < 5) await _migrateIndependentClients(db);
        },
      ),
    );
    _database = opened;
    return opened;
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }

  static Future<void> _migrateThreeDayPlanPrice(DatabaseExecutor db) async {
    final rows = await db.query(
      'entities',
      columns: ['json'],
      where: 'type = ? AND id = ?',
      whereArgs: ['PLAN', _threeDayPlanId],
    );
    if (rows.isEmpty) return;
    final plan = Map<String, dynamic>.from(
      jsonDecode(rows.first['json'] as String) as Map,
    );
    if ((plan['price'] as num?)?.toDouble() != 10000) return;
    plan['price'] = 9000;
    await db.update(
      'entities',
      {
        'json': jsonEncode(plan),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'type = ? AND id = ?',
      whereArgs: ['PLAN', _threeDayPlanId],
    );
  }

  static Future<void> _migrateIndependentClients(DatabaseExecutor db) async {
    final rows = await db.query(
      'entities',
      columns: ['id', 'json'],
      where: 'type = ?',
      whereArgs: ['CLIENT'],
    );
    for (final row in rows) {
      final client = Map<String, dynamic>.from(
        jsonDecode(row['json'] as String) as Map,
      );
      if (client['customerType'] != 'INDEPENDENTE') continue;
      client['customerType'] = 'ANONIMO';
      await db.update(
        'entities',
        {
          'json': jsonEncode(client),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'type = ? AND id = ?',
        whereArgs: ['CLIENT', row['id']],
      );
    }
  }

  /// Cópia local dos dados do servidor: cada entidade guarda o JSON tal
  /// como a API o devolve; `snapshots` guarda listas de apoio.
  static Future<void> createLocalStore(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS entities (
        type TEXT NOT NULL,
        id TEXT NOT NULL,
        json TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        PRIMARY KEY (type, id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS snapshots (
        key TEXT PRIMARY KEY,
        json TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  static Future<void> createSchema(DatabaseExecutor db) async {
    final batch = db.batch();

    batch.execute('''
      CREATE TABLE clients (
        id TEXT PRIMARY KEY,
        code TEXT NOT NULL,
        name TEXT NOT NULL,
        phone TEXT NOT NULL,
        phone_raw TEXT,
        block TEXT,
        residence_type TEXT NOT NULL,
        building TEXT,
        apartment TEXT,
        location_reference TEXT,
        notes TEXT,
        status TEXT NOT NULL,
        source TEXT NOT NULL,
        campaign_id TEXT,
        registered_by TEXT,
        consent_operational INTEGER NOT NULL DEFAULT 1,
        consent_marketing INTEGER NOT NULL DEFAULT 0,
        consent_version TEXT,
        inactive_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_state TEXT NOT NULL DEFAULT 'SINCRONIZADO'
      )
    ''');
    batch.execute('CREATE INDEX idx_clients_name ON clients(name)');
    batch.execute('CREATE INDEX idx_clients_phone ON clients(phone)');
    batch.execute('CREATE INDEX idx_clients_status ON clients(status)');

    batch.execute('''
      CREATE TABLE orders (
        id TEXT PRIMARY KEY,
        code TEXT NOT NULL,
        client_id TEXT NOT NULL,
        client_name TEXT NOT NULL,
        status TEXT NOT NULL,
        total_amount REAL NOT NULL DEFAULT 0,
        item_summary TEXT NOT NULL,
        scheduled_for TEXT NOT NULL,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_state TEXT NOT NULL DEFAULT 'SINCRONIZADO'
      )
    ''');
    batch.execute('CREATE INDEX idx_orders_client ON orders(client_id)');
    batch.execute('CREATE INDEX idx_orders_status ON orders(status)');

    batch.execute('''
      CREATE TABLE deliveries (
        id TEXT PRIMARY KEY,
        order_id TEXT NOT NULL,
        client_id TEXT NOT NULL,
        client_name TEXT NOT NULL,
        courier_name TEXT NOT NULL,
        status TEXT NOT NULL,
        scheduled_for TEXT NOT NULL,
        full_bottles_out INTEGER NOT NULL DEFAULT 0,
        empty_bottles_in INTEGER NOT NULL DEFAULT 0,
        amount_collected REAL NOT NULL DEFAULT 0,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_state TEXT NOT NULL DEFAULT 'SINCRONIZADO'
      )
    ''');
    batch.execute('CREATE INDEX idx_deliveries_status ON deliveries(status)');
    batch.execute(
      'CREATE INDEX idx_deliveries_client ON deliveries(client_id)',
    );

    batch.execute('''
      CREATE TABLE bottle_balances (
        client_id TEXT PRIMARY KEY,
        client_name TEXT NOT NULL,
        full_with_client INTEGER NOT NULL DEFAULT 0,
        empty_with_client INTEGER NOT NULL DEFAULT 0,
        last_movement_at TEXT
      )
    ''');

    batch.execute('''
      CREATE TABLE bottle_movements (
        id TEXT PRIMARY KEY,
        client_id TEXT NOT NULL,
        client_name TEXT NOT NULL,
        movement_type TEXT NOT NULL,
        full_out INTEGER NOT NULL DEFAULT 0,
        empty_in INTEGER NOT NULL DEFAULT 0,
        notes TEXT,
        occurred_at TEXT NOT NULL,
        sync_state TEXT NOT NULL DEFAULT 'SINCRONIZADO'
      )
    ''');
    batch.execute(
      'CREATE INDEX idx_bottle_movements_client ON bottle_movements(client_id)',
    );
    batch.execute(
      'CREATE INDEX idx_bottle_movements_date ON bottle_movements(occurred_at)',
    );

    batch.execute('''
      CREATE TABLE finance_movements (
        id TEXT PRIMARY KEY,
        movement_type TEXT NOT NULL,
        amount REAL NOT NULL,
        category TEXT NOT NULL,
        description TEXT NOT NULL,
        payment_method TEXT NOT NULL,
        reference TEXT,
        client_id TEXT,
        order_id TEXT,
        payable_id TEXT,
        occurred_at TEXT NOT NULL,
        created_at TEXT NOT NULL,
        sync_state TEXT NOT NULL DEFAULT 'SINCRONIZADO'
      )
    ''');
    batch.execute(
      'CREATE INDEX idx_finance_date ON finance_movements(occurred_at)',
    );
    batch.execute(
      'CREATE INDEX idx_finance_type ON finance_movements(movement_type)',
    );

    batch.execute('''
      CREATE TABLE payables (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        payee TEXT NOT NULL,
        category TEXT NOT NULL,
        amount REAL NOT NULL,
        due_date TEXT NOT NULL,
        alert_date TEXT NOT NULL,
        status TEXT NOT NULL,
        recurrence TEXT NOT NULL,
        notes TEXT,
        updated_at TEXT NOT NULL,
        sync_state TEXT NOT NULL DEFAULT 'SINCRONIZADO'
      )
    ''');
    batch.execute('CREATE INDEX idx_payables_status ON payables(status)');
    batch.execute('CREATE INDEX idx_payables_due ON payables(due_date)');

    batch.execute('''
      CREATE TABLE outbox (
        local_sequence INTEGER PRIMARY KEY AUTOINCREMENT,
        event_id TEXT NOT NULL UNIQUE,
        event_type TEXT NOT NULL,
        aggregate_type TEXT NOT NULL,
        aggregate_id TEXT NOT NULL,
        payload TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'PENDENTE',
        attempts INTEGER NOT NULL DEFAULT 0,
        last_error TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        server_sequence INTEGER
      )
    ''');
    batch.execute('CREATE INDEX idx_outbox_status ON outbox(status)');

    batch.execute('''
      CREATE TABLE app_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await batch.commit(noResult: true);
  }
}
