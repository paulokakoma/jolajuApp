import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/delivery.dart';
import '../models/driver.dart';

class LocalStorageService {
  LocalStorageService(this._db);

  final Database _db;

  static const _activeDriverKey = 'jolaju_active_driver_v1';
  static const _biometricDriverKey = 'jolaju_biometric_driver_v1';
  static const _biometricEnabledKey = 'jolaju_biometric_enabled_v1';

  static Future<LocalStorageService> create({
    DatabaseFactory? factory,
    String? dbPath,
    bool singleInstance = true,
  }) async {
    final dbFactory = factory ?? databaseFactory;
    final resolvedPath =
        dbPath ??
        p.join(await dbFactory.getDatabasesPath(), 'jolaju_entregador.db');

    final db = await dbFactory.openDatabase(
      resolvedPath,
      options: OpenDatabaseOptions(
        version: 8,
        onCreate: _onCreate,
        onUpgrade: _onUpgrade,
        singleInstance: singleInstance,
      ),
    );
    return LocalStorageService(db);
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE deliveries (
        driver_id TEXT NOT NULL,
        id TEXT NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        nome_cliente TEXT NOT NULL,
        telefone TEXT NOT NULL,
        tipo_morada TEXT NOT NULL,
        quadra TEXT NOT NULL,
        predio TEXT,
        apartamento TEXT,
        numero_casa TEXT,
        galao_atual TEXT NOT NULL,
        galao_receber TEXT NOT NULL,
        garrafao_vazio_recolhido INTEGER NOT NULL DEFAULT 0,
        qtd_garrafoes_vazios_recolhidos INTEGER NOT NULL DEFAULT 0,
        galaoes_vazios_recolhidos_json TEXT,
        galaoes_registados_json TEXT,
        status TEXT NOT NULL,
        observacoes TEXT,
        motivo_nao_realizacao TEXT,
        data_agendada TEXT,
        atualizado_em TEXT,
        is_synced INTEGER NOT NULL DEFAULT 1,
        codigo TEXT,
        descricao TEXT,
        valor_total REAL NOT NULL DEFAULT 0,
        valor_recebido REAL,
        metodo_pagamento TEXT,
        remarcada INTEGER NOT NULL DEFAULT 0,
        qtd_garrafoes INTEGER NOT NULL DEFAULT 1,
        customer_type TEXT,
        PRIMARY KEY (driver_id, id)
      )
    ''');

    await db.execute('''
      CREATE TABLE sync_metadata (
        driver_id TEXT PRIMARY KEY,
        last_sync_at TEXT,
        sync_cycle INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await _createOfflineCredentials(db);
  }

  /// Verificador da senha de cada entregador que já entrou neste telefone
  /// (para entrar sem internet). Nunca guarda a senha.
  static Future<void> _createOfflineCredentials(Database db) => db.execute('''
    CREATE TABLE IF NOT EXISTS offline_credentials (
      username TEXT PRIMARY KEY,
      driver_json TEXT NOT NULL,
      salt TEXT NOT NULL,
      hash TEXT NOT NULL,
      iterations INTEGER NOT NULL,
      updated_at TEXT NOT NULL
    )
  ''');

  static Future<void> _onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE deliveries ADD COLUMN data_agendada TEXT');
    }
    if (oldVersion < 3) {
      await db.execute(
        'ALTER TABLE deliveries ADD COLUMN galaoes_vazios_recolhidos_json TEXT',
      );
    }
    if (oldVersion < 4) {
      await db.execute(
        'ALTER TABLE deliveries ADD COLUMN galaoes_registados_json TEXT',
      );
    }
    if (oldVersion < 6) {
      await _createOfflineCredentials(db);
    }
    if (oldVersion < 5) {
      for (final column in const [
        'codigo TEXT',
        'descricao TEXT',
        'valor_total REAL NOT NULL DEFAULT 0',
        'valor_recebido REAL',
        'metodo_pagamento TEXT',
      ]) {
        await db.execute('ALTER TABLE deliveries ADD COLUMN $column');
      }
    }
    if (oldVersion < 7) {
      for (final column in const [
        'remarcada INTEGER NOT NULL DEFAULT 0',
        'qtd_garrafoes INTEGER NOT NULL DEFAULT 1',
      ]) {
        await db.execute('ALTER TABLE deliveries ADD COLUMN $column');
      }
    }
    if (oldVersion < 8) {
      await db.execute('ALTER TABLE deliveries ADD COLUMN customer_type TEXT');
    }
  }

  Future<void> close() async {
    await _db.close();
  }

  // --- Deliveries (scoped by driverId) ---

  /// Dias de histórico guardados no telefone.
  static const historyDays = 15;

  Future<List<Delivery>> getDeliveries(String driverId) async {
    await _purgeOld(driverId);
    final rows = await _db.query(
      'deliveries',
      where: 'driver_id = ?',
      whereArgs: [driverId],
      orderBy: 'sort_order ASC',
    );
    return rows.map(_deliveryFromRow).toList();
  }

  /// Apaga as entregas já feitas e sincronizadas com mais de [historyDays]
  /// dias. As pendentes (mesmo expiradas) ficam até serem resolvidas.
  /// As que ainda têm alterações por enviar ficam até sincronizarem.
  Future<void> _purgeOld(String driverId) async {
    final cutoff = DateTime.now()
        .subtract(const Duration(days: historyDays))
        .toIso8601String();
    await _db.delete(
      'deliveries',
      where:
          'driver_id = ? AND is_synced = 1 AND status != ? '
          'AND data_agendada IS NOT NULL AND data_agendada < ?',
      whereArgs: [driverId, DeliveryStatus.pendente.name, cutoff],
    );
  }

  // --- Credenciais offline (uma por entregador) ---

  Future<void> saveOfflineCredential({
    required String username,
    required Driver driver,
    required String salt,
    required String hash,
    required int iterations,
  }) async {
    await _db.insert('offline_credentials', {
      'username': username.trim().toLowerCase(),
      'driver_json': jsonEncode(driver.toJson()),
      'salt': salt,
      'hash': hash,
      'iterations': iterations,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<({Driver driver, String salt, String hash, int iterations})?>
  getOfflineCredential(String username) async {
    final rows = await _db.query(
      'offline_credentials',
      where: 'username = ?',
      whereArgs: [username.trim().toLowerCase()],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    return (
      driver: Driver.fromJson(
        jsonDecode(row['driver_json'] as String) as Map<String, dynamic>,
      ),
      salt: row['salt'] as String,
      hash: row['hash'] as String,
      iterations: row['iterations'] as int,
    );
  }

  Future<void> saveDeliveries(
    String driverId,
    List<Delivery> deliveries,
  ) async {
    await _db.transaction((txn) async {
      await txn.delete(
        'deliveries',
        where: 'driver_id = ?',
        whereArgs: [driverId],
      );
      for (var i = 0; i < deliveries.length; i++) {
        await txn.insert(
          'deliveries',
          _deliveryToRow(driverId, deliveries[i], sortOrder: i),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> updateDelivery(String driverId, Delivery delivery) async {
    await _db.update(
      'deliveries',
      {
        'nome_cliente': delivery.nomeCliente,
        'telefone': delivery.telefone,
        'tipo_morada': delivery.tipoMorada.name,
        'quadra': delivery.quadra,
        'predio': delivery.predio,
        'apartamento': delivery.apartamento,
        'numero_casa': delivery.numeroCasa,
        'galao_atual': delivery.galaoAtual,
        'galao_receber': delivery.galaoReceber,
        'garrafao_vazio_recolhido': delivery.garrafaoVazioRecolhido ? 1 : 0,
        'qtd_garrafoes_vazios_recolhidos':
            delivery.qtdGarrafoesVaziosRecolhidos,
        'galaoes_vazios_recolhidos_json': jsonEncode(
          delivery.galaoesVaziosRecolhidos,
        ),
        'galaoes_registados_json': jsonEncode(delivery.galaoesRegistados),
        'status': delivery.status.name,
        'observacoes': delivery.observacoes,
        'motivo_nao_realizacao': delivery.motivoNaoRealizacao,
        'data_agendada': delivery.dataAgendada?.toIso8601String(),
        'atualizado_em': delivery.atualizadoEm?.toIso8601String(),
        'is_synced': delivery.isSynced ? 1 : 0,
        'codigo': delivery.codigo,
        'descricao': delivery.descricao,
        'valor_total': delivery.valorTotal,
        'valor_recebido': delivery.valorRecebido,
        'metodo_pagamento': delivery.metodoPagamento,
        'remarcada': delivery.remarcada ? 1 : 0,
        'qtd_garrafoes': delivery.qtdGarrafoes,
        'customer_type': delivery.customerType,
      },
      where: 'driver_id = ? AND id = ?',
      whereArgs: [driverId, delivery.id],
    );
  }

  Future<bool> hasStoredDeliveries(String driverId) async {
    final result = await _db.rawQuery(
      'SELECT COUNT(1) AS total FROM sync_metadata WHERE driver_id = ?',
      [driverId],
    );
    final count = Sqflite.firstIntValue(result) ?? 0;
    return count > 0;
  }

  // --- Sync metadata (scoped by driverId) ---

  Future<DateTime?> getLastSyncAt(String driverId) async {
    final rows = await _db.query(
      'sync_metadata',
      columns: ['last_sync_at'],
      where: 'driver_id = ?',
      whereArgs: [driverId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final raw = rows.first['last_sync_at'] as String?;
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> setLastSyncAt(String driverId, DateTime dateTime) async {
    final currentCycle = await getSyncCycle(driverId);
    await _db.insert('sync_metadata', {
      'driver_id': driverId,
      'last_sync_at': dateTime.toIso8601String(),
      'sync_cycle': currentCycle,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> getSyncCycle(String driverId) async {
    final rows = await _db.query(
      'sync_metadata',
      columns: ['sync_cycle'],
      where: 'driver_id = ?',
      whereArgs: [driverId],
      limit: 1,
    );
    if (rows.isEmpty) return 0;
    return (rows.first['sync_cycle'] as int?) ?? 0;
  }

  Future<void> setSyncCycle(String driverId, int cycle) async {
    final lastSync = await getLastSyncAt(driverId);
    await _db.insert('sync_metadata', {
      'driver_id': driverId,
      'last_sync_at': lastSync?.toIso8601String(),
      'sync_cycle': cycle,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // --- Auth & Biometric persistence ---

  Future<Driver?> getActiveDriver() async {
    final raw = await _getSetting(_activeDriverKey);
    if (raw == null || raw.isEmpty) return null;
    return Driver.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveActiveDriver(Driver? driver) async {
    if (driver == null) {
      await _deleteSetting(_activeDriverKey);
    } else {
      await _setSetting(_activeDriverKey, jsonEncode(driver.toJson()));
    }
  }

  Future<Driver?> getBiometricDriver() async {
    final raw = await _getSetting(_biometricDriverKey);
    if (raw == null || raw.isEmpty) return null;
    return Driver.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveBiometricDriver(Driver? driver) async {
    if (driver == null) {
      await _deleteSetting(_biometricDriverKey);
    } else {
      await _setSetting(_biometricDriverKey, jsonEncode(driver.toJson()));
    }
  }

  Future<bool> isBiometricEnabled() async {
    final raw = await _getSetting(_biometricEnabledKey);
    return raw == 'true';
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    await _setSetting(_biometricEnabledKey, enabled ? 'true' : 'false');
  }

  // --- Helpers ---

  /// Valores genéricos (ex.: tokens da sessão da API).
  Future<String?> readValue(String key) => _getSetting(key);
  Future<void> writeValue(String key, String value) => _setSetting(key, value);
  Future<void> deleteValue(String key) => _deleteSetting(key);

  Future<String?> _getSetting(String key) async {
    final rows = await _db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> _setSetting(String key, String value) async {
    await _db.insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> _deleteSetting(String key) async {
    await _db.delete('app_settings', where: 'key = ?', whereArgs: [key]);
  }

  Map<String, Object?> _deliveryToRow(
    String driverId,
    Delivery d, {
    required int sortOrder,
  }) {
    return {
      'driver_id': driverId,
      'id': d.id,
      'sort_order': sortOrder,
      'nome_cliente': d.nomeCliente,
      'telefone': d.telefone,
      'tipo_morada': d.tipoMorada.name,
      'quadra': d.quadra,
      'predio': d.predio,
      'apartamento': d.apartamento,
      'numero_casa': d.numeroCasa,
      'galao_atual': d.galaoAtual,
      'galao_receber': d.galaoReceber,
      'garrafao_vazio_recolhido': d.garrafaoVazioRecolhido ? 1 : 0,
      'qtd_garrafoes_vazios_recolhidos': d.qtdGarrafoesVaziosRecolhidos,
      'galaoes_vazios_recolhidos_json': jsonEncode(d.galaoesVaziosRecolhidos),
      'galaoes_registados_json': jsonEncode(d.galaoesRegistados),
      'status': d.status.name,
      'observacoes': d.observacoes,
      'motivo_nao_realizacao': d.motivoNaoRealizacao,
      'data_agendada': d.dataAgendada?.toIso8601String(),
      'atualizado_em': d.atualizadoEm?.toIso8601String(),
      'is_synced': d.isSynced ? 1 : 0,
      'codigo': d.codigo,
      'descricao': d.descricao,
      'valor_total': d.valorTotal,
      'valor_recebido': d.valorRecebido,
      'metodo_pagamento': d.metodoPagamento,
      'remarcada': d.remarcada ? 1 : 0,
      'qtd_garrafoes': d.qtdGarrafoes,
      'customer_type': d.customerType,
    };
  }

  Delivery _deliveryFromRow(Map<String, Object?> row) {
    final scheduledRaw = row['data_agendada'] as String?;
    final collectedCodesRaw = row['galaoes_vazios_recolhidos_json'] as String?;
    final registeredCodesRaw = row['galaoes_registados_json'] as String?;
    final updatedRaw = row['atualizado_em'] as String?;
    return Delivery(
      id: row['id'] as String,
      nomeCliente: row['nome_cliente'] as String,
      telefone: row['telefone'] as String,
      tipoMorada: TipoMorada.fromValue(row['tipo_morada'] as String),
      quadra: row['quadra'] as String,
      predio: row['predio'] as String?,
      apartamento: row['apartamento'] as String?,
      numeroCasa: row['numero_casa'] as String?,
      galaoAtual: row['galao_atual'] as String,
      galaoReceber: row['galao_receber'] as String,
      garrafaoVazioRecolhido:
          (row['garrafao_vazio_recolhido'] as int? ?? 0) == 1,
      qtdGarrafoesVaziosRecolhidos:
          row['qtd_garrafoes_vazios_recolhidos'] as int? ?? 0,
      galaoesVaziosRecolhidos: collectedCodesRaw == null
          ? const []
          : (jsonDecode(collectedCodesRaw) as List<dynamic>).cast<String>(),
      galaoesRegistados: registeredCodesRaw == null
          ? const []
          : (jsonDecode(registeredCodesRaw) as List<dynamic>).cast<String>(),
      status: DeliveryStatus.fromValue(row['status'] as String),
      observacoes: row['observacoes'] as String?,
      motivoNaoRealizacao: row['motivo_nao_realizacao'] as String?,
      dataAgendada: scheduledRaw == null
          ? null
          : DateTime.tryParse(scheduledRaw),
      atualizadoEm: updatedRaw == null ? null : DateTime.tryParse(updatedRaw),
      isSynced: (row['is_synced'] as int? ?? 1) == 1,
      codigo: row['codigo'] as String? ?? '',
      descricao: row['descricao'] as String? ?? '',
      valorTotal: (row['valor_total'] as num?)?.toDouble() ?? 0,
      valorRecebido: (row['valor_recebido'] as num?)?.toDouble(),
      metodoPagamento: row['metodo_pagamento'] as String?,
      remarcada: (row['remarcada'] as int? ?? 0) == 1,
      qtdGarrafoes: row['qtd_garrafoes'] as int? ?? 1,
      customerType: row['customer_type'] as String?,
    );
  }
}
