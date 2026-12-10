import 'dart:convert';

enum OutboxStatus {
  pendente('PENDENTE'),
  enviado('ENVIADO'),
  aceite('ACEITE'),
  duplicado('DUPLICADO'),
  rejeitado('REJEITADO'),
  conflito('CONFLITO');

  const OutboxStatus(this.code);
  final String code;

  static OutboxStatus fromCode(String? code) {
    return OutboxStatus.values.firstWhere(
      (status) => status.code == code,
      orElse: () => OutboxStatus.pendente,
    );
  }
}

class OutboxEntry {
  const OutboxEntry({
    required this.localSequence,
    required this.eventId,
    required this.eventType,
    required this.aggregateType,
    required this.aggregateId,
    required this.payload,
    required this.status,
    required this.attempts,
    required this.createdAt,
    required this.updatedAt,
    this.lastError,
  });

  final int localSequence;
  final String eventId;
  final String eventType;
  final String aggregateType;
  final String aggregateId;
  final Map<String, dynamic> payload;
  final OutboxStatus status;
  final int attempts;
  final String? lastError;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isPending => status == OutboxStatus.pendente;

  bool get isTerminal =>
      status == OutboxStatus.aceite || status == OutboxStatus.duplicado;

  factory OutboxEntry.fromDbMap(Map<String, dynamic> map) {
    Map<String, dynamic> payload = const {};
    final raw = map['payload'];
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          payload = Map<String, dynamic>.from(decoded);
        }
      } on FormatException {
        payload = {'raw': raw};
      }
    } else if (raw is Map) {
      payload = Map<String, dynamic>.from(raw);
    }

    return OutboxEntry(
      localSequence: (map['local_sequence'] as int?) ?? 0,
      eventId: map['event_id'] as String? ?? '',
      eventType: map['event_type'] as String? ?? '',
      aggregateType: map['aggregate_type'] as String? ?? '',
      aggregateId: map['aggregate_id'] as String? ?? '',
      payload: payload,
      status: OutboxStatus.fromCode(map['status'] as String?),
      attempts: (map['attempts'] as int?) ?? 0,
      lastError: map['last_error'] as String?,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      updatedAt: DateTime.tryParse(map['updated_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> get eventEnvelope => {
        'event_id': eventId,
        'event_type': eventType,
        'schema_version': 1,
        'occurred_at': createdAt.toUtc().toIso8601String(),
        'aggregate_type': aggregateType,
        'aggregate_id': aggregateId,
        'idempotency_key': eventId,
        'local_sequence': localSequence,
        ...payload,
      };
}
