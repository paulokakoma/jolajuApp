import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exception.dart';
import '../../core/utils/phone_normalizer.dart';
import '../local/app_database.dart';
import '../models/client.dart';
import '../outbox/outbox_service.dart';

class PhoneCheckResult {
  const PhoneCheckResult({
    required this.normalizedPhone,
    this.existing,
    this.error,
  });

  final String? normalizedPhone;
  final Client? existing;
  final String? error;

  bool get isValid => error == null && normalizedPhone != null;
  bool get exists => existing != null;
}

/// Repositório de clientes: leitura local e escrita local + outbox.
class ClientRepository {
  ClientRepository({required this.database, required this.outbox});

  final AppDatabase database;
  final OutboxService outbox;
  final Uuid _uuid = const Uuid();

  Future<List<Client>> list({
    String? query,
    ClientStatus? status,
    int limit = 200,
  }) async {
    final where = <String>['deleted_at IS NULL'];
    final args = <Object?>[];
    if (status != null) {
      where.add('status = ?');
      args.add(status.code);
    }
    final term = query?.trim();
    if (term != null && term.isNotEmpty) {
      where.add(
        '(LOWER(name) LIKE ? OR phone LIKE ? OR LOWER(code) LIKE ? '
        'OR LOWER(block) LIKE ?)',
      );
      final like = '%${term.toLowerCase()}%';
      args.addAll([like, '%$term%', like, like]);
    }
    final rows = await database.db.query(
      'clients',
      where: where.join(' AND '),
      whereArgs: args,
      orderBy: 'updated_at DESC',
      limit: limit,
    );
    return rows.map(Client.fromDbMap).toList();
  }

  Future<Client?> findById(String id) async {
    final rows = await database.db.query(
      'clients',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Client.fromDbMap(rows.first);
  }

  Future<Client?> findByPhone(String phone) async {
    final normalized = PhoneNormalizer.tryNormalize(phone);
    if (normalized == null) return null;
    final rows = await database.db.query(
      'clients',
      where: 'phone = ? AND deleted_at IS NULL',
      whereArgs: [normalized],
      limit: 1,
    );
    return rows.isEmpty ? null : Client.fromDbMap(rows.first);
  }

  Future<PhoneCheckResult> checkPhone(String raw) async {
    try {
      final normalized = PhoneNormalizer.normalize(raw);
      final existing = await findByPhone(normalized);
      return PhoneCheckResult(normalizedPhone: normalized, existing: existing);
    } on FormatException catch (error) {
      return PhoneCheckResult(normalizedPhone: null, error: error.message);
    }
  }

  Future<int> countActive() async {
    final result = await database.db.rawQuery(
      'SELECT COUNT(*) AS total FROM clients '
      'WHERE status = ? AND deleted_at IS NULL',
      [ClientStatus.ativo.code],
    );
    return (result.first['total'] as int?) ?? 0;
  }

  Future<Map<ClientStatus, int>> countByStatus() async {
    final rows = await database.db.rawQuery(
      'SELECT status, COUNT(*) AS total FROM clients '
      'WHERE deleted_at IS NULL GROUP BY status',
    );
    final result = <ClientStatus, int>{};
    for (final row in rows) {
      result[ClientStatus.fromCode(row['status'] as String?)] =
          (row['total'] as int?) ?? 0;
    }
    return result;
  }

  Future<Client> createLocal({
    required String name,
    required String phoneRaw,
    required String block,
    required ResidenceType residenceType,
    required String locationReference,
    required bool consentOperational,
    bool consentMarketing = false,
    String? building,
    String? apartment,
    String? notes,
    ClientStatus status = ClientStatus.ativo,
    ClientSource source = ClientSource.windows,
    String? campaignId,
    String? registeredBy,
    String consentVersion = 'v1',
    String? customerType,
  }) async {
    final trimmedName = name.trim();
    _validateAddress(
      name: trimmedName,
      block: block,
      residenceType: residenceType,
      building: building,
      apartment: apartment,
    );
    if (!consentOperational) {
      throw const AppException(
        'O consentimento operacional é obrigatório.',
        code: 'CONSENT_REQUIRED',
      );
    }
    final phone = PhoneNormalizer.normalize(phoneRaw);
    final existing = await findByPhone(phone);
    if (existing != null) {
      throw AppException(
        'Já existe um cliente com este telefone (${existing.name}).',
        code: 'DUPLICATE_PHONE',
      );
    }

    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final client = Client(
      id: id,
      code: await _nextLocalCode(),
      name: trimmedName,
      phone: phone,
      phoneRaw: phoneRaw.trim(),
      block: block.trim(),
      residenceType: residenceType,
      building: _nullIfEmpty(building),
      apartment: _nullIfEmpty(apartment),
      locationReference: locationReference.trim(),
      notes: _nullIfEmpty(notes),
      status: status,
      source: source,
      campaignId: campaignId,
      registeredBy: registeredBy,
      customerType: customerType,
      consentOperational: true,
      consentMarketing: consentMarketing,
      consentVersion: consentVersion,
      createdAt: now,
      updatedAt: now,
      syncStatus: 'PENDENTE',
    );

    await database.db.transaction((txn) async {
      await txn.insert('clients', {
        ...client.toDbMap(),
        'customer_type': ?customerType,
      });
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.clientCreated,
        aggregateType: 'CLIENT',
        aggregateId: id,
        payload: {
          'client_id': id,
          'name': client.name,
          'phone': client.phone,
          'phone_raw': client.phoneRaw,
          'block': client.block,
          'residence_type': client.residenceType.code,
          'building': client.building,
          'apartment': client.apartment,
          'location_reference': client.locationReference,
          'notes': client.notes,
          'status': client.status.code,
          'source': client.source.code,
          'campaign_id': client.campaignId,
          'consent_operational': client.consentOperational,
          'consent_marketing': client.consentMarketing,
          'consent_version': client.consentVersion,
          'customer_type': ?customerType,
        },
        occurredAt: now,
      );
    });
    return client;
  }

  Future<Client> changeStatus(
    Client client,
    ClientStatus newStatus, {
    String? reason,
  }) async {
    if (client.status == newStatus) {
      throw const AppException(
        'O cliente já se encontra neste estado.',
        code: 'SAME_STATUS',
      );
    }
    if (newStatus == ClientStatus.inativo &&
        (reason == null || reason.trim().isEmpty)) {
      throw const AppException(
        'Indique o motivo da inativação.',
        code: 'REASON_REQUIRED',
      );
    }
    final now = DateTime.now().toUtc();
    final updated = Client(
      id: client.id,
      code: client.code,
      name: client.name,
      phone: client.phone,
      phoneRaw: client.phoneRaw,
      block: client.block,
      residenceType: client.residenceType,
      building: client.building,
      apartment: client.apartment,
      locationReference: client.locationReference,
      notes: client.notes,
      status: newStatus,
      source: client.source,
      campaignId: client.campaignId,
      registeredBy: client.registeredBy,
      customerType: client.customerType,
      consentOperational: client.consentOperational,
      consentMarketing: client.consentMarketing,
      consentVersion: client.consentVersion,
      inactiveAt: newStatus == ClientStatus.inativo ? now : null,
      createdAt: client.createdAt,
      updatedAt: now,
      syncStatus: 'PENDENTE',
    );
    await database.db.transaction((txn) async {
      await txn.update(
        'clients',
        {
          'status': newStatus.code,
          'inactive_at': updated.inactiveAt?.toIso8601String(),
          'updated_at': now.toIso8601String(),
          'sync_status': 'PENDENTE',
        },
        where: 'id = ?',
        whereArgs: [client.id],
      );
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.clientStatusChanged,
        aggregateType: 'CLIENT',
        aggregateId: client.id,
        payload: {
          'client_id': client.id,
          'from': client.status.code,
          'to': newStatus.code,
          'reason': reason,
        },
        occurredAt: now,
      );
    });
    return updated;
  }

  /// Altera os dados do cliente (o código, a origem e o estado não mudam).
  Future<Client> updateLocal(
    Client client, {
    required String name,
    required String phoneRaw,
    required String block,
    required ResidenceType residenceType,
    required String locationReference,
    String? building,
    String? apartment,
    String? notes,
    String? customerType,
  }) async {
    final trimmedName = name.trim();
    _validateAddress(
      name: trimmedName,
      block: block,
      residenceType: residenceType,
      building: building,
      apartment: apartment,
    );
    final phone = PhoneNormalizer.normalize(phoneRaw);
    final other = await findByPhone(phone);
    if (other != null && other.id != client.id) {
      throw AppException(
        'Já existe outro cliente com este telefone (${other.name}).',
        code: 'DUPLICATE_PHONE',
      );
    }
    final now = DateTime.now().toUtc();
    final values = <String, Object?>{
      'name': trimmedName,
      'phone': phone,
      'phone_raw': phoneRaw.trim(),
      'block': block.trim(),
      'residence_type': residenceType.code,
      'building': _nullIfEmpty(building),
      'apartment': residenceType.isBuilding ? _nullIfEmpty(apartment) : null,
      'location_reference': locationReference.trim(),
      'notes': _nullIfEmpty(notes),
      'customer_type': ?customerType,
      'updated_at': now.toIso8601String(),
      'sync_status': 'PENDENTE',
    };
    await database.db.transaction((txn) async {
      await txn.update(
        'clients',
        values,
        where: 'id = ?',
        whereArgs: [client.id],
      );
      // O nome e o telefone guardados nas encomendas e entregas acompanham.
      for (final table in const ['orders', 'deliveries']) {
        await txn.update(
          table,
          {'client_name': trimmedName, 'client_phone': phone},
          where: 'client_id = ?',
          whereArgs: [client.id],
        );
      }
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.clientUpdated,
        aggregateType: 'CLIENT',
        aggregateId: client.id,
        payload: {
          'client_id': client.id,
          'name': trimmedName,
          'phone': phone,
          'phone_raw': phoneRaw.trim(),
          'block': block.trim(),
          'residence_type': residenceType.code,
          'building': values['building'],
          'apartment': values['apartment'],
          'location_reference': locationReference.trim(),
          'notes': values['notes'],
          'customer_type': ?customerType,
        },
        occurredAt: now,
      );
    });
    return (await findById(client.id))!;
  }

  /// Apaga o cliente: sai das listas; encomendas, entregas e pagamentos ficam.
  Future<void> deleteLocal(Client client) async {
    final now = DateTime.now().toUtc();
    await database.db.transaction((txn) async {
      await txn.update(
        'clients',
        {
          'deleted_at': now.toIso8601String(),
          'updated_at': now.toIso8601String(),
          'sync_status': 'PENDENTE',
        },
        where: 'id = ?',
        whereArgs: [client.id],
      );
      await AppDatabase.purgeWorkOfDeletedClients(txn, clientId: client.id);
      await outbox.enqueue(
        txn,
        eventType: OutboxEvents.clientDeleted,
        aggregateType: 'CLIENT',
        aggregateId: client.id,
        payload: {'client_id': client.id},
        occurredAt: now,
      );
    });
  }

  /// Nome e morada na Centralidade da Caála: quadra + casa ou prédio + apt.
  void _validateAddress({
    required String name,
    required String block,
    required ResidenceType residenceType,
    String? building,
    String? apartment,
  }) {
    if (name.length < 2) {
      throw const AppException(
        'Indique o nome do cliente.',
        code: 'INVALID_NAME',
      );
    }
    if (!Caala.isValidQuadra(block)) {
      throw const AppException(
        'Indique o número da quadra (Centralidade da Caála).',
        code: 'INVALID_BLOCK',
      );
    }
    if (building == null || building.trim().isEmpty) {
      throw AppException(
        residenceType.isBuilding
            ? 'Indique o número do prédio.'
            : 'Indique o número da casa.',
        code: 'BUILDING_REQUIRED',
      );
    }
    if (residenceType.isBuilding &&
        (apartment == null || apartment.trim().isEmpty)) {
      throw const AppException(
        'Indique o apartamento.',
        code: 'APARTMENT_REQUIRED',
      );
    }
  }

  /// Aplica um cliente vindo do servidor (pull de sincronização).
  Future<void> upsertFromRemote(Client client) async {
    await database.db.insert(
      'clients',
      client.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String> _nextLocalCode() async {
    final total = await database.count('clients');
    return 'LOC-${(total + 1).toString().padLeft(5, '0')}';
  }

  String? _nullIfEmpty(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return value.trim();
  }
}
