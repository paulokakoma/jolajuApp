import 'sync_state.dart';

enum MessageDirection {
  inbound('IN', 'Recebida'),
  outbound('OUT', 'Enviada');

  const MessageDirection(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static MessageDirection fromApi(String? value) {
    final normalized = value?.toUpperCase().trim();
    return MessageDirection.values.firstWhere(
      (direction) =>
          direction.apiValue == normalized ||
          direction.name.toUpperCase() == normalized,
      orElse: () => MessageDirection.inbound,
    );
  }
}

enum MessageStatus {
  recebida('RECEBIDA', 'Recebida'),
  enviada('ENVIADA', 'Enviada'),
  emFila('EM_FILA', 'Em fila'),
  falhou('FALHOU', 'Falhou');

  const MessageStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static MessageStatus fromApi(String? value) {
    final normalized = value?.toUpperCase().trim();
    return MessageStatus.values.firstWhere(
      (status) =>
          status.apiValue == normalized || status.name.toUpperCase() == normalized,
      orElse: () => MessageStatus.recebida,
    );
  }
}

class WhatsappConversation {
  const WhatsappConversation({
    required this.id,
    required this.clientName,
    required this.phone,
    required this.lastMessage,
    required this.lastMessageAt,
    required this.unreadCount,
    this.clientId,
    this.isArchived = false,
    this.syncState = LocalSyncState.synced,
  });

  final String id;
  final String? clientId;
  final String clientName;
  final String phone;
  final String lastMessage;
  final DateTime lastMessageAt;
  final int unreadCount;
  final bool isArchived;
  final LocalSyncState syncState;

  String get initials {
    final parts = clientName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Map<String, Object?> toDbMap() => {
        'id': id,
        'client_id': clientId,
        'client_name': clientName,
        'phone': phone,
        'last_message': lastMessage,
        'last_message_at': lastMessageAt.toUtc().toIso8601String(),
        'unread_count': unreadCount,
        'is_archived': isArchived ? 1 : 0,
        'sync_state': syncState.dbValue,
      };

  factory WhatsappConversation.fromDbMap(Map<String, Object?> map) {
    return WhatsappConversation(
      id: map['id']!.toString(),
      clientId: _nullable(map['client_id']),
      clientName: (map['client_name'] ?? '').toString(),
      phone: (map['phone'] ?? '').toString(),
      lastMessage: (map['last_message'] ?? '').toString(),
      lastMessageAt: _asDate(map['last_message_at']) ?? DateTime.now(),
      unreadCount: _asInt(map['unread_count']),
      isArchived: _asBool(map['is_archived']),
      syncState: LocalSyncState.fromDb(map['sync_state']?.toString()),
    );
  }

  factory WhatsappConversation.fromApiJson(Map<String, dynamic> json) {
    return WhatsappConversation(
      id: (json['id'] ?? '').toString(),
      clientId: _nullable(json['clientId'] ?? json['client_id']),
      clientName:
          (json['clientName'] ?? json['client_name'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      lastMessage:
          (json['lastMessage'] ?? json['last_message'] ?? '').toString(),
      lastMessageAt: _asDate(
            json['lastMessageAt'] ?? json['last_message_at'],
          ) ??
          DateTime.now(),
      unreadCount: _asInt(json['unreadCount'] ?? json['unread_count']),
      isArchived: _asBool(json['isArchived'] ?? json['is_archived']),
    );
  }

  WhatsappConversation copyWith({
    String? lastMessage,
    DateTime? lastMessageAt,
    int? unreadCount,
    bool? isArchived,
    LocalSyncState? syncState,
  }) {
    return WhatsappConversation(
      id: id,
      clientId: clientId,
      clientName: clientName,
      phone: phone,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
      unreadCount: unreadCount ?? this.unreadCount,
      isArchived: isArchived ?? this.isArchived,
      syncState: syncState ?? this.syncState,
    );
  }

  static String? _nullable(Object? value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static int _asInt(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static bool _asBool(Object? value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is num) return value != 0;
    return value.toString().toLowerCase() == 'true';
  }

  static DateTime? _asDate(Object? value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString())?.toLocal();
  }
}

class WhatsappMessage {
  const WhatsappMessage({
    required this.id,
    required this.conversationId,
    required this.direction,
    required this.body,
    required this.sentAt,
    required this.status,
    this.syncState = LocalSyncState.synced,
  });

  final String id;
  final String conversationId;
  final MessageDirection direction;
  final String body;
  final DateTime sentAt;
  final MessageStatus status;
  final LocalSyncState syncState;

  bool get isInbound => direction == MessageDirection.inbound;

  Map<String, Object?> toDbMap() => {
        'id': id,
        'conversation_id': conversationId,
        'direction': direction.apiValue,
        'body': body,
        'sent_at': sentAt.toUtc().toIso8601String(),
        'status': status.apiValue,
        'sync_state': syncState.dbValue,
      };

  factory WhatsappMessage.fromDbMap(Map<String, Object?> map) {
    return WhatsappMessage(
      id: map['id']!.toString(),
      conversationId: (map['conversation_id'] ?? '').toString(),
      direction: MessageDirection.fromApi(map['direction']?.toString()),
      body: (map['body'] ?? '').toString(),
      sentAt: _asDate(map['sent_at']) ?? DateTime.now(),
      status: MessageStatus.fromApi(map['status']?.toString()),
      syncState: LocalSyncState.fromDb(map['sync_state']?.toString()),
    );
  }

  factory WhatsappMessage.fromApiJson(Map<String, dynamic> json) {
    return WhatsappMessage(
      id: (json['id'] ?? json['waMessageId'] ?? '').toString(),
      conversationId:
          (json['conversationId'] ?? json['conversation_id'] ?? '').toString(),
      direction: MessageDirection.fromApi(json['direction']?.toString()),
      body: (json['body'] ?? json['text'] ?? '').toString(),
      sentAt: _asDate(json['sentAt'] ?? json['sent_at']) ?? DateTime.now(),
      status: MessageStatus.fromApi(json['status']?.toString()),
    );
  }

  static DateTime? _asDate(Object? value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString())?.toLocal();
  }
}
