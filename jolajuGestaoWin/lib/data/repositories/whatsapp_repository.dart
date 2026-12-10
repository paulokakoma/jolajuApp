import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

import '../local/app_database.dart';
import '../models/whatsapp.dart';
import '../outbox/outbox_service.dart';

class WhatsAppRepository {
  WhatsAppRepository({required this.database, required this.outbox});

  final AppDatabase database;
  final OutboxService outbox;
  final Uuid _uuid = const Uuid();

  Future<List<Conversation>> conversations({String? query}) async {
    final term = query?.trim();
    final rows = await database.db.query(
      'conversations',
      where: term == null || term.isEmpty
          ? null
          : '(LOWER(contact_name) LIKE ? OR phone LIKE ? OR LOWER(last_message) LIKE ?)',
      whereArgs: term == null || term.isEmpty
          ? null
          : [
              '%${term.toLowerCase()}%',
              '%$term%',
              '%${term.toLowerCase()}%',
            ],
      orderBy: 'last_message_at DESC',
      limit: 300,
    );
    return rows.map(Conversation.fromDbMap).toList();
  }

  Future<List<WhatsAppMessage>> messages(String conversationId) async {
    final rows = await database.db.query(
      'whatsapp_messages',
      where: 'conversation_id = ?',
      whereArgs: [conversationId],
      orderBy: 'sent_at ASC',
    );
    return rows.map(WhatsAppMessage.fromDbMap).toList();
  }

  Future<void> markRead(String conversationId) async {
    await database.db.update(
      'conversations',
      {'unread_count': 0},
      where: 'id = ?',
      whereArgs: [conversationId],
    );
  }

  Future<void> updateStatus(
    Conversation conversation,
    ConversationStatus status,
  ) async {
    await database.db.update(
      'conversations',
      {
        'status': status.code,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [conversation.id],
    );
  }

  /// Coloca uma resposta na fila local. O envio real depende da API WhatsApp,
  /// que ainda não está implementada no backend; fica em `EM_FILA`.
  Future<WhatsAppMessage> queueMessage({
    required Conversation conversation,
    required String body,
    bool internalNote = false,
  }) async {
    final now = DateTime.now().toUtc();
    final message = WhatsAppMessage(
      id: _uuid.v4(),
      conversationId: conversation.id,
      direction: MessageDirection.outgoing,
      body: body.trim(),
      status: internalNote ? MessageStatus.lida : MessageStatus.emFila,
      sentAt: now,
      isInternalNote: internalNote,
    );

    await database.db.transaction((txn) async {
      await txn.insert('whatsapp_messages', message.toDbMap());
      if (!internalNote) {
        await txn.update(
          'conversations',
          {
            'last_message': message.body,
            'last_message_at': now.toIso8601String(),
            'updated_at': now.toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [conversation.id],
        );
        await outbox.enqueue(
          txn,
          eventType: OutboxEvents.whatsappQueued,
          aggregateType: 'CONVERSATION',
          aggregateId: conversation.id,
          payload: {
            'message_id': message.id,
            'conversation_id': conversation.id,
            'phone': conversation.phone,
            'body': message.body,
            'direction': message.direction.code,
            'queued_at': now.toIso8601String(),
          },
          occurredAt: now,
        );
      }
    });
    return message;
  }
}
