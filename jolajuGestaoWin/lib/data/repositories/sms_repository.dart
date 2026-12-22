import 'package:uuid/uuid.dart';

import '../local/app_database.dart';
import '../outbox/outbox_service.dart';

/// SMS guardado neste computador.
class SmsMessageRow {
  const SmsMessageRow({
    required this.id,
    required this.phone,
    required this.text,
    required this.status,
    required this.createdAt,
    this.clientId,
    this.clientName,
    this.error,
    this.sentAt,
  });

  final String id;
  final String? clientId;
  final String? clientName;
  final String phone;
  final String text;
  final String status;
  final String? error;
  final DateTime createdAt;
  final DateTime? sentAt;

  factory SmsMessageRow.fromDb(Map<String, Object?> r) => SmsMessageRow(
    id: r['id'] as String,
    clientId: r['client_id'] as String?,
    clientName: r['client_name'] as String?,
    phone: r['phone'] as String? ?? '',
    text: r['text'] as String? ?? '',
    status: r['status'] as String? ?? 'PENDENTE',
    error: r['error'] as String?,
    createdAt:
        DateTime.tryParse(r['created_at'] as String? ?? '')?.toLocal() ??
        DateTime.now(),
    sentAt: DateTime.tryParse(r['sent_at'] as String? ?? '')?.toLocal(),
  );
}

/// Destinatário de um SMS.
class SmsRecipient {
  const SmsRecipient({required this.phone, this.clientId, this.clientName});
  final String phone;
  final String? clientId;
  final String? clientName;
}

/// SMS aos clientes (substitui o WhatsApp). Grava aqui e põe na fila; o
/// servidor envia pela MIMO quando se sincroniza.
class SmsRepository {
  SmsRepository({required this.database, required this.outbox});

  final AppDatabase database;
  final OutboxService outbox;
  static const _uuid = Uuid();

  /// Um SMS por destinatário, tudo numa transação.
  Future<int> queue(List<SmsRecipient> recipients, String text) async {
    final body = text.trim();
    if (body.isEmpty || recipients.isEmpty) return 0;
    final now = DateTime.now().toUtc().toIso8601String();
    await database.db.transaction((txn) async {
      for (final r in recipients) {
        final id = _uuid.v4();
        await txn.insert('sms_messages', {
          'id': id,
          'client_id': r.clientId,
          'client_name': r.clientName,
          'phone': r.phone,
          'text': body,
          'status': 'PENDENTE',
          'created_at': now,
        });
        await outbox.enqueue(
          txn,
          eventType: OutboxEvents.smsQueued,
          aggregateType: 'SMS',
          aggregateId: id,
          payload: {
            'sms_id': id,
            'client_id': ?r.clientId,
            'phone': r.phone,
            'text': body,
          },
        );
      }
    });
    return recipients.length;
  }

  Future<List<SmsMessageRow>> history({int limit = 500}) async {
    final rows = await database.db.query(
      'sms_messages',
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return rows.map(SmsMessageRow.fromDb).toList();
  }

  /// Clientes com telefone: todos os ativos, ou só os de uma quadra.
  Future<List<SmsRecipient>> clients({String? block}) async {
    final rows = await database.db.query(
      'clients',
      columns: ['id', 'name', 'phone'],
      where: block == null
          ? "status != 'INATIVO' AND phone != '' AND deleted_at IS NULL"
          : "status != 'INATIVO' AND phone != '' AND deleted_at IS NULL "
                "AND block = ?",
      whereArgs: block == null ? null : [block],
      orderBy: 'name COLLATE NOCASE',
    );
    return [
      for (final r in rows)
        SmsRecipient(
          phone: r['phone'] as String,
          clientId: r['id'] as String,
          clientName: r['name'] as String,
        ),
    ];
  }
}
