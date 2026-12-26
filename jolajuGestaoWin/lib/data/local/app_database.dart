import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Inicializa o motor SQLite para desktop (Windows/macOS/Linux).
void initializeDesktopDatabaseFactory() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
}

/// Base de dados local offline-first da aplicação Windows.
///
/// Todas as escritas de negócio e a respetiva entrada na outbox são feitas na
/// mesma transação. O SQLite nunca é fonte de verdade do negócio: é a cópia de
/// trabalho do dispositivo.
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;

  static const int schemaVersion = 12;
  static const String _threeDayPlanId = '00000000-0000-4000-9000-000000000002';
  static const String fileName = 'jolaju_gestao.db';
  static const String _usersTableSql = '''
    CREATE TABLE users (
      id TEXT PRIMARY KEY NOT NULL,
      username TEXT NOT NULL UNIQUE,
      email TEXT,
      full_name TEXT NOT NULL,
      roles_json TEXT NOT NULL,
      cached_at TEXT NOT NULL,
      offline_salt TEXT,
      offline_hash TEXT,
      offline_iterations INTEGER,
      offline_enabled INTEGER NOT NULL DEFAULT 0,
      status TEXT NOT NULL DEFAULT 'ACTIVE'
    )
  ''';

  /// Tabelas de referência preenchidas pelo pull de sincronização.
  static const List<String> _referenceTablesSql = [
    // SMS aos clientes (MIMO): ficam aqui e seguem pela fila; o servidor
    // envia e devolve o estado (PENDENTE, ENVIADA, FALHADA).
    '''
    CREATE TABLE sms_messages (
      id TEXT PRIMARY KEY NOT NULL,
      client_id TEXT,
      client_name TEXT,
      phone TEXT NOT NULL,
      text TEXT NOT NULL,
      status TEXT NOT NULL,
      error TEXT,
      created_at TEXT NOT NULL,
      sent_at TEXT
    )
    ''',
    // Planos, promoções, subscrições e garrafões: guardados como JSON (com os
    // campos da API), para a gestão trabalhar sem ligação.
    '''
    CREATE TABLE entities (
      type TEXT NOT NULL,
      id TEXT NOT NULL,
      json TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      PRIMARY KEY (type, id)
    )
    ''',
    '''
    CREATE TABLE finance_categories (
      id TEXT PRIMARY KEY NOT NULL,
      name TEXT NOT NULL,
      movement_type TEXT,
      updated_at TEXT NOT NULL
    )
    ''',
    '''
    CREATE TABLE remote_payables (
      id TEXT PRIMARY KEY NOT NULL,
      name TEXT NOT NULL,
      payee TEXT NOT NULL,
      category_id TEXT,
      payable_type TEXT NOT NULL,
      recurrence TEXT NOT NULL,
      notes TEXT,
      active INTEGER NOT NULL DEFAULT 1,
      updated_at TEXT NOT NULL
    )
    ''',
  ];

  static Future<AppDatabase> open({String? databasePath}) async {
    final path = databasePath ?? await _defaultPath();
    await _applyPendingRestore(path);
    final database = await databaseFactory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
      ),
    );
    await _ensureIndexes(database);
    await purgeWorkOfDeletedClients(database);
    return AppDatabase._(database);
  }

  /// Cliente apagado: as encomendas e entregas por concluir (com ou sem
  /// subscrição) saem; as concluídas ficam como histórico.
  static Future<void> purgeWorkOfDeletedClients(
    DatabaseExecutor db, {
    String? clientId,
  }) async {
    final gone = clientId == null
        ? 'SELECT id FROM clients WHERE deleted_at IS NOT NULL'
        : '?';
    final args = [?clientId];
    await db.rawDelete(
      "DELETE FROM deliveries WHERE status NOT IN ('CONCLUIDA', 'PARCIAL') "
      'AND client_id IN ($gone)',
      args,
    );
    await db.rawDelete(
      "DELETE FROM orders WHERE status != 'CONCLUIDA' "
      'AND client_id IN ($gone)',
      args,
    );
  }

  /// Índices nas datas usadas pelo painel, listas e relatórios.
  static Future<void> _ensureIndexes(Database db) async {
    const indexes = [
      (
        'deliveries',
        'CREATE INDEX IF NOT EXISTS idx_deliveries_scheduled '
            'ON deliveries (scheduled_at)',
      ),
      (
        'deliveries',
        'CREATE INDEX IF NOT EXISTS idx_deliveries_courier '
            'ON deliveries (courier_id)',
      ),
      (
        'orders',
        'CREATE INDEX IF NOT EXISTS idx_orders_created ON orders (created_at)',
      ),
      (
        'clients',
        'CREATE INDEX IF NOT EXISTS idx_clients_created ON clients (created_at)',
      ),
      (
        'clients',
        'CREATE INDEX IF NOT EXISTS idx_clients_updated ON clients (updated_at)',
      ),
      (
        'finance_movements',
        'CREATE INDEX IF NOT EXISTS idx_finance_client '
            'ON finance_movements (client_id)',
      ),
    ];
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final existingTables = tables.map((row) => row['name'] as String).toSet();
    for (final (table, sql) in indexes) {
      if (existingTables.contains(table)) await db.execute(sql);
    }
  }

  static Future<AppDatabase> openInMemory() async {
    final database = await databaseFactory.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(version: schemaVersion, onCreate: _onCreate),
    );
    return AppDatabase._(database);
  }

  static Future<String> _defaultPath() async {
    final directory = await getApplicationSupportDirectory();
    final folder = Directory(p.join(directory.path, 'JolajuGestao'));
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }
    return p.join(folder.path, fileName);
  }

  static Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();

    batch.execute('''
      CREATE TABLE clients (
        id TEXT PRIMARY KEY,
        code TEXT NOT NULL,
        name TEXT NOT NULL,
        phone TEXT NOT NULL,
        phone_raw TEXT NOT NULL,
        block TEXT NOT NULL,
        residence_type TEXT NOT NULL,
        building TEXT,
        apartment TEXT,
        location_reference TEXT NOT NULL,
        notes TEXT,
        status TEXT NOT NULL,
        source TEXT NOT NULL,
        campaign_id TEXT,
        registered_by TEXT,
        consent_operational INTEGER NOT NULL DEFAULT 0,
        consent_marketing INTEGER NOT NULL DEFAULT 0,
        consent_version TEXT,
        inactive_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'PENDENTE'
      )
    ''');
    batch.execute('CREATE UNIQUE INDEX idx_clients_phone ON clients (phone)');
    batch.execute('CREATE INDEX idx_clients_status ON clients (status)');
    batch.execute('CREATE INDEX idx_clients_name ON clients (name)');

    batch.execute('''
      CREATE TABLE orders (
        id TEXT PRIMARY KEY,
        code TEXT NOT NULL,
        client_id TEXT NOT NULL,
        client_name TEXT,
        client_phone TEXT,
        status TEXT NOT NULL,
        description TEXT NOT NULL,
        bottles_full INTEGER NOT NULL DEFAULT 0,
        bottles_empty INTEGER NOT NULL DEFAULT 0,
        total_amount REAL NOT NULL DEFAULT 0,
        notes TEXT,
        delivery_id TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'PENDENTE'
      )
    ''');
    batch.execute('CREATE INDEX idx_orders_client ON orders (client_id)');
    batch.execute('CREATE INDEX idx_orders_status ON orders (status)');

    batch.execute('''
      CREATE TABLE deliveries (
        id TEXT PRIMARY KEY,
        code TEXT NOT NULL,
        order_id TEXT NOT NULL,
        client_id TEXT NOT NULL,
        client_name TEXT,
        client_phone TEXT,
        courier_name TEXT,
        courier_id TEXT,
        status TEXT NOT NULL,
        scheduled_at TEXT NOT NULL,
        completed_at TEXT,
        bottles_delivered INTEGER NOT NULL DEFAULT 0,
        bottles_collected INTEGER NOT NULL DEFAULT 0,
        amount_collected REAL NOT NULL DEFAULT 0,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'PENDENTE'
      )
    ''');
    batch.execute('CREATE INDEX idx_deliveries_status ON deliveries (status)');
    batch.execute(
      'CREATE INDEX idx_deliveries_client ON deliveries (client_id)',
    );
    batch.execute('CREATE INDEX idx_deliveries_order ON deliveries (order_id)');

    batch.execute('''
      CREATE TABLE bottle_balances (
        id TEXT PRIMARY KEY,
        holder_type TEXT NOT NULL,
        holder_id TEXT NOT NULL,
        holder_name TEXT NOT NULL,
        full_count INTEGER NOT NULL DEFAULT 0,
        empty_count INTEGER NOT NULL DEFAULT 0,
        damaged_count INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
      )
    ''');
    batch.execute(
      'CREATE INDEX idx_bottle_balances_holder ON bottle_balances (holder_type, holder_id)',
    );

    batch.execute('''
      CREATE TABLE bottle_movements (
        id TEXT PRIMARY KEY,
        bottle_code TEXT,
        quantity INTEGER NOT NULL,
        state TEXT NOT NULL,
        from_holder_type TEXT NOT NULL,
        from_holder_name TEXT NOT NULL,
        to_holder_type TEXT NOT NULL,
        to_holder_name TEXT NOT NULL,
        occurred_at TEXT NOT NULL,
        notes TEXT,
        sync_status TEXT NOT NULL DEFAULT 'PENDENTE'
      )
    ''');
    batch.execute(
      'CREATE INDEX idx_bottle_movements_date ON bottle_movements (occurred_at)',
    );

    batch.execute('''
      CREATE TABLE finance_movements (
        id TEXT PRIMARY KEY,
        movement_type TEXT NOT NULL,
        amount REAL NOT NULL,
        occurred_at TEXT NOT NULL,
        category TEXT NOT NULL,
        description TEXT NOT NULL,
        payment_method TEXT NOT NULL,
        reference TEXT,
        responsible TEXT NOT NULL,
        client_id TEXT,
        order_id TEXT,
        payable_id TEXT,
        notes TEXT,
        created_offline INTEGER NOT NULL DEFAULT 1,
        sync_status TEXT NOT NULL DEFAULT 'PENDENTE',
        created_at TEXT NOT NULL
      )
    ''');
    batch.execute(
      'CREATE INDEX idx_finance_occurred ON finance_movements (occurred_at)',
    );
    batch.execute(
      'CREATE INDEX idx_finance_type ON finance_movements (movement_type)',
    );

    batch.execute('''
      CREATE TABLE payables (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        payee TEXT NOT NULL,
        category TEXT NOT NULL,
        payable_type TEXT NOT NULL,
        estimated_amount REAL NOT NULL,
        due_date TEXT NOT NULL,
        alert_date TEXT NOT NULL,
        status TEXT NOT NULL,
        paid_amount REAL NOT NULL DEFAULT 0,
        recurrence TEXT NOT NULL DEFAULT 'NENHUMA',
        notes TEXT,
        payable_id TEXT,
        created_at TEXT NOT NULL,
        sync_status TEXT NOT NULL DEFAULT 'PENDENTE'
      )
    ''');
    batch.execute('CREATE INDEX idx_payables_due ON payables (due_date)');
    batch.execute(
      'CREATE INDEX idx_payables_template ON payables (payable_id)',
    );
    batch.execute('CREATE INDEX idx_payables_status ON payables (status)');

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
        updated_at TEXT NOT NULL
      )
    ''');
    batch.execute('CREATE INDEX idx_outbox_status ON outbox (status)');

    batch.execute('''
      CREATE TABLE sync_state (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    batch.execute('''
      CREATE TABLE app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    batch.execute(_usersTableSql);
    for (final sql in _referenceTablesSql) {
      batch.execute(sql);
    }

    await batch.commit(noResult: true);
    await _addColumnIfMissing(db, 'clients', 'customer_type', 'TEXT');
    await _addColumnIfMissing(db, 'clients', 'deleted_at', 'TEXT');
  }

  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    // Migrações idempotentes: há bases cujo número de versão não corresponde
    // às colunas existentes, por isso só se acrescenta o que falta.
    await db.execute(
      _usersTableSql.replaceFirst('CREATE TABLE', 'CREATE TABLE IF NOT EXISTS'),
    );
    await _addColumnIfMissing(db, 'users', 'offline_salt', 'TEXT');
    await _addColumnIfMissing(db, 'users', 'offline_hash', 'TEXT');
    await _addColumnIfMissing(db, 'users', 'offline_iterations', 'INTEGER');
    await _addColumnIfMissing(
      db,
      'users',
      'offline_enabled',
      'INTEGER NOT NULL DEFAULT 0',
    );

    await _addColumnIfMissing(
      db,
      'users',
      'status',
      "TEXT NOT NULL DEFAULT 'ACTIVE'",
    );
    await _addColumnIfMissing(db, 'deliveries', 'courier_id', 'TEXT');
    // O WhatsApp foi substituído por SMS: as tabelas antigas saem.
    await db.execute('DROP TABLE IF EXISTS whatsapp_messages');
    await db.execute('DROP TABLE IF EXISTS conversations');
    // Tipo de cliente: SUBSCRITO ou ANONIMO.
    await _addColumnIfMissing(db, 'clients', 'customer_type', 'TEXT');
    // Cliente apagado pela gestão: sai das listas, o histórico fica.
    await _addColumnIfMissing(db, 'clients', 'deleted_at', 'TEXT');

    if (await _addColumnIfMissing(db, 'payables', 'payable_id', 'TEXT')) {
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_payables_template ON payables (payable_id)',
      );
    }
    for (final sql in _referenceTablesSql) {
      await db.execute(
        sql.replaceFirst('CREATE TABLE', 'CREATE TABLE IF NOT EXISTS'),
      );
    }
    if (oldVersion < 9) await _migrateThreeDayPlanPrice(db);
    if (oldVersion < 12) {
      // Só há clientes ativos e inativos.
      final clientColumns = await db.rawQuery('PRAGMA table_info(clients)');
      if (clientColumns.isNotEmpty) {
        await db.execute(
          "UPDATE clients SET status = 'ATIVO' "
          "WHERE status IN ('PROSPECTO', 'INTERESSADO')",
        );
      }
    }
    if (oldVersion < 10) {
      final clientColumns = await db.rawQuery('PRAGMA table_info(clients)');
      if (clientColumns.isNotEmpty) {
        await db.execute(
          "UPDATE clients SET customer_type = 'ANONIMO' "
          "WHERE UPPER(customer_type) = 'INDEPENDENTE'",
        );
      }
    }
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

  /// Acrescenta a coluna se a tabela existir e ainda não a tiver.
  /// Devolve `true` se a coluna foi criada.
  static Future<bool> _addColumnIfMissing(
    Database db,
    String table,
    String column,
    String definition,
  ) async {
    final columns = await db.rawQuery('PRAGMA table_info($table)');
    if (columns.isEmpty || columns.any((c) => c['name'] == column)) {
      return false;
    }
    await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    return true;
  }

  Future<int> count(String table) async {
    final result = await db.rawQuery('SELECT COUNT(*) AS total FROM $table');
    return (result.first['total'] as int?) ?? 0;
  }

  Future<void> clearOperationalData() async {
    const tables = [
      'clients',
      'orders',
      'deliveries',
      'bottle_balances',
      'bottle_movements',
      'finance_movements',
      'payables',
      'finance_categories',
      'remote_payables',
      'sms_messages',
      'outbox',
      // Sem o cursor, o próximo pull volta a trazer tudo do servidor.
      'sync_state',
    ];
    final batch = db.batch();
    for (final table in tables) {
      batch.delete(table);
    }
    await batch.commit(noResult: true);
  }

  Future<void> close() => db.close();

  // ------------------------------------------------------ Cópias de segurança

  /// Pasta das cópias, ao lado da base.
  Directory get backupDirectory =>
      Directory(p.join(p.dirname(db.path), 'copias'));

  /// Cópia consistente da base aberta (`VACUUM INTO`).
  Future<File> createBackup() async {
    final folder = backupDirectory;
    if (!await folder.exists()) await folder.create(recursive: true);
    final now = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final name =
        'jolaju-${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}${two(now.second)}.db';
    final target = p.join(folder.path, name);
    await db.execute('VACUUM INTO ?', [target]);
    return File(target);
  }

  /// Cópias existentes, as mais recentes primeiro.
  Future<List<File>> listBackups() async {
    final folder = backupDirectory;
    if (!await folder.exists()) return const [];
    final files = await folder
        .list()
        .where((e) => e is File && e.path.endsWith('.db'))
        .cast<File>()
        .toList();
    files.sort((a, b) => b.path.compareTo(a.path));
    return files;
  }

  /// Marca [backup] para substituir a base no próximo arranque (não se
  /// substitui um ficheiro SQLite aberto).
  Future<void> scheduleRestore(File backup) async {
    await File('${db.path}.restaurar').writeAsString(backup.path, flush: true);
  }

  static Future<void> _applyPendingRestore(String path) async {
    final marker = File('$path.restaurar');
    if (!await marker.exists()) return;
    final source = File((await marker.readAsString()).trim());
    if (await source.exists()) {
      final current = File(path);
      if (await current.exists()) {
        await current.copy('$path.antes-restauro.bak');
      }
      for (final suffix in const ['-wal', '-shm']) {
        final side = File('$path$suffix');
        if (await side.exists()) await side.delete();
      }
      await source.copy(path);
    }
    await marker.delete();
  }
}
