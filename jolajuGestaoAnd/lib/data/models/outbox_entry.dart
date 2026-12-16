import 'dart:convert';

enum OutboxStatus {
  pending('PENDENTE', 'Pendente'),
  sent('ENVIADO', 'Enviado'),
  accepted('ACEITE', 'Aceite'),
  duplicate('DUPLICADO', 'Duplicado'),
  rejected('REJEITADO', 'Rejeitado'),
  conflict('CONFLITO', 'Conflito');

  const OutboxStatus(this.dbValue, this.label);

  final String dbValue;
  final String label;

  bool get isFinal =>
      this == OutboxStatus.accepted || this == OutboxStatus.duplicate;

  static OutboxStatus fromDb(String? value) {
    return OutboxStatus.values.firstWhere(
      (status) => status.dbValue == value?.toUpperCase(),
      orElse: () => OutboxStatus.pending,
    );
  }

  static OutboxStatus fromServer(String? value) {
    final normalized = value?.toUpperCase().trim();
    return switch (normalized) {
      'ACCEPTED' || 'ACEITE' => OutboxStatus.accepted,
      'DUPLICATE' || 'DUPLICADO' => OutboxStatus.duplicate,
      'REJECTED' || 'REJEITADO' => OutboxStatus.rejected,
      'CONFLICT' || 'CONFLITO' => OutboxStatus.conflict,
      _ => OutboxStatus.pending,
    };
  }
}

class OutboxEntry {
  const OutboxEntry({
    required this.localSequence,
    required this.eventId,
    required this.eventType,
    required this.aggregateType,
    required this.aggregateId,
    required this.envelope,
    required this.status,
    required this.attempts,
    required this.createdAt,
    required this.updatedAt,
    this.lastError,
    this.serverSequence,
  });

  final int localSequence;
  final String eventId;
  final String eventType;
  final String aggregateType;
  final String aggregateId;
  final Map<String, dynamic> envelope;
  final OutboxStatus status;
  final int attempts;
  final String? lastError;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int? serverSequence;

  String get envelopeJson => jsonEncode(envelope);

  factory OutboxEntry.fromDbMap(Map<String, Object?> map) {
    final rawPayload = map['payload']?.toString() ?? '{}';
    Map<String, dynamic> payload;
    try {
      final decoded = jsonDecode(rawPayload);
      payload = decoded is Map<String, dynamic>
          ? decoded
          : <String, dynamic>{'payload': decoded};
    } on FormatException {
      payload = <String, dynamic>{};
    }

    return OutboxEntry(
      localSequence: _asInt(map['local_sequence']),
      eventId: (map['event_id'] ?? '').toString(),
      eventType: (map['event_type'] ?? '').toString(),
      aggregateType: (map['aggregate_type'] ?? '').toString(),
      aggregateId: (map['aggregate_id'] ?? '').toString(),
      envelope: payload,
      status: OutboxStatus.fromDb(map['status']?.toString()),
      attempts: _asInt(map['attempts']),
      lastError: map['last_error']?.toString(),
      createdAt: _asDate(map['created_at']) ?? DateTime.now(),
      updatedAt: _asDate(map['updated_at']) ?? DateTime.now(),
      serverSequence: map['server_sequence'] == null
          ? null
          : _asInt(map['server_sequence']),
    );
  }

  static int _asInt(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static DateTime? _asDate(Object? value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString())?.toLocal();
  }
}

class OutboxPushResult {
  const OutboxPushResult({
    required this.eventId,
    required this.status,
    this.message,
    this.serverSequence,
  });

  final String eventId;
  final OutboxStatus status;
  final String? message;
  final int? serverSequence;

  factory OutboxPushResult.fromJson(Map<String, dynamic> json) {
    final rawServerSequence =
        json['serverSequence'] ??
        json['server_sequence'] ??
        json['serverSequence'];
    return OutboxPushResult(
      eventId: (json['eventId'] ?? json['event_id'] ?? json['id'] ?? '')
          .toString(),
      status: OutboxStatus.fromServer(
        json['result']?.toString() ??
            json['status']?.toString() ??
            json['outcome']?.toString(),
      ),
      message: (json['message'] ?? json['reason'] ?? json['error'])?.toString(),
      serverSequence: rawServerSequence == null
          ? null
          : int.tryParse(rawServerSequence.toString()),
    );
  }
}
