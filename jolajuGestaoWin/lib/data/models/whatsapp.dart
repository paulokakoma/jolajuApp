enum ConversationStatus {
  nova('NOVA', 'Nova'),
  aberta('ABERTA', 'Aberta'),
  pendente('PENDENTE', 'Pendente'),
  resolvida('RESOLVIDA', 'Resolvida'),
  bloqueada('BLOQUEADA', 'Bloqueada');

  const ConversationStatus(this.code, this.label);
  final String code;
  final String label;

  static ConversationStatus fromCode(String? code) {
    return ConversationStatus.values.firstWhere(
      (status) => status.code == code,
      orElse: () => ConversationStatus.aberta,
    );
  }
}

enum MessageDirection {
  incoming('IN', 'Recebida'),
  outgoing('OUT', 'Enviada');

  const MessageDirection(this.code, this.label);
  final String code;
  final String label;

  static MessageDirection fromCode(String? code) {
    return MessageDirection.values.firstWhere(
      (direction) => direction.code == code,
      orElse: () => MessageDirection.incoming,
    );
  }
}

enum MessageStatus {
  emFila('EM_FILA', 'Em fila'),
  enviada('ENVIADA', 'Enviada'),
  entregue('ENTREGUE', 'Entregue'),
  lida('LIDA', 'Lida'),
  falhou('FALHOU', 'Falhou'),
  recebida('RECEBIDA', 'Recebida');

  const MessageStatus(this.code, this.label);
  final String code;
  final String label;

  static MessageStatus fromCode(String? code) {
    return MessageStatus.values.firstWhere(
      (status) => status.code == code,
      orElse: () => MessageStatus.recebida,
    );
  }
}

class Conversation {
  const Conversation({
    required this.id,
    required this.contactName,
    required this.phone,
    required this.status,
    required this.unreadCount,
    required this.lastMessageAt,
    required this.updatedAt,
    this.lastMessage,
    this.assignedTo,
    this.clientId,
  });

  final String id;
  final String contactName;
  final String phone;
  final ConversationStatus status;
  final String? lastMessage;
  final DateTime lastMessageAt;
  final int unreadCount;
  final String? assignedTo;
  final String? clientId;
  final DateTime updatedAt;

  factory Conversation.fromDbMap(Map<String, dynamic> map) {
    return Conversation(
      id: map['id'] as String,
      contactName: map['contact_name'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      status: ConversationStatus.fromCode(map['status'] as String?),
      lastMessage: map['last_message'] as String?,
      lastMessageAt:
          DateTime.tryParse(map['last_message_at']?.toString() ?? '') ??
              DateTime.now().toUtc(),
      unreadCount: (map['unread_count'] as int?) ?? 0,
      assignedTo: map['assigned_to'] as String?,
      clientId: map['client_id'] as String?,
      updatedAt: DateTime.tryParse(map['updated_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }
}

class WhatsAppMessage {
  const WhatsAppMessage({
    required this.id,
    required this.conversationId,
    required this.direction,
    required this.body,
    required this.status,
    required this.sentAt,
    required this.isInternalNote,
    this.waMessageId,
  });

  final String id;
  final String conversationId;
  final MessageDirection direction;
  final String body;
  final MessageStatus status;
  final String? waMessageId;
  final DateTime sentAt;
  final bool isInternalNote;

  factory WhatsAppMessage.fromDbMap(Map<String, dynamic> map) {
    return WhatsAppMessage(
      id: map['id'] as String,
      conversationId: map['conversation_id'] as String? ?? '',
      direction: MessageDirection.fromCode(map['direction'] as String?),
      body: map['body'] as String? ?? '',
      status: MessageStatus.fromCode(map['status'] as String?),
      waMessageId: map['wa_message_id'] as String?,
      sentAt: DateTime.tryParse(map['sent_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      isInternalNote: (map['is_internal_note'] as int? ?? 0) == 1,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'conversation_id': conversationId,
        'direction': direction.code,
        'body': body,
        'status': status.code,
        'wa_message_id': waMessageId,
        'sent_at': sentAt.toUtc().toIso8601String(),
        'is_internal_note': isInternalNote ? 1 : 0,
      };
}
