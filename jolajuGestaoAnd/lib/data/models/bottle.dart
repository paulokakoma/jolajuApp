import 'sync_state.dart';

enum BottleMovementType {
  entrega('ENTREGA', 'Entrega'),
  recolha('RECOLHA', 'Recolha'),
  ajuste('AJUSTE', 'Ajuste');

  const BottleMovementType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static BottleMovementType fromApi(String? value) {
    final normalized = value?.toUpperCase().trim();
    return BottleMovementType.values.firstWhere(
      (type) =>
          type.apiValue == normalized || type.name.toUpperCase() == normalized,
      orElse: () => BottleMovementType.entrega,
    );
  }
}

class BottleBalance {
  const BottleBalance({
    required this.clientId,
    required this.clientName,
    required this.fullWithClient,
    required this.emptyWithClient,
    this.lastMovementAt,
    this.syncState = LocalSyncState.synced,
  });

  final String clientId;
  final String clientName;
  final int fullWithClient;
  final int emptyWithClient;
  final DateTime? lastMovementAt;
  final LocalSyncState syncState;

  int get totalWithClient => fullWithClient + emptyWithClient;

  Map<String, Object?> toDbMap() => {
        'client_id': clientId,
        'client_name': clientName,
        'full_with_client': fullWithClient,
        'empty_with_client': emptyWithClient,
        'last_movement_at': lastMovementAt?.toUtc().toIso8601String(),
      };

  factory BottleBalance.fromDbMap(Map<String, Object?> map) {
    return BottleBalance(
      clientId: (map['client_id'] ?? '').toString(),
      clientName: (map['client_name'] ?? '').toString(),
      fullWithClient: _asInt(map['full_with_client']),
      emptyWithClient: _asInt(map['empty_with_client']),
      lastMovementAt: _asDate(map['last_movement_at']),
    );
  }

  factory BottleBalance.fromApiJson(Map<String, dynamic> json) {
    return BottleBalance(
      clientId: (json['clientId'] ?? json['client_id'] ?? '').toString(),
      clientName:
          (json['clientName'] ?? json['client_name'] ?? '').toString(),
      fullWithClient: _asInt(
        json['fullWithClient'] ?? json['full_with_client'] ?? json['full'],
      ),
      emptyWithClient: _asInt(
        json['emptyWithClient'] ?? json['empty_with_client'] ?? json['empty'],
      ),
      lastMovementAt: _asDate(
        json['lastMovementAt'] ?? json['last_movement_at'],
      ),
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

class BottleMovement {
  const BottleMovement({
    required this.id,
    required this.clientId,
    required this.clientName,
    required this.type,
    required this.fullOut,
    required this.emptyIn,
    required this.occurredAt,
    this.notes,
    this.syncState = LocalSyncState.synced,
  });

  final String id;
  final String clientId;
  final String clientName;
  final BottleMovementType type;
  final int fullOut;
  final int emptyIn;
  final String? notes;
  final DateTime occurredAt;
  final LocalSyncState syncState;

  bool get isPositive => fullOut >= 0 || emptyIn >= 0;

  Map<String, Object?> toDbMap() => {
        'id': id,
        'client_id': clientId,
        'client_name': clientName,
        'movement_type': type.apiValue,
        'full_out': fullOut,
        'empty_in': emptyIn,
        'notes': notes,
        'occurred_at': occurredAt.toUtc().toIso8601String(),
        'sync_state': syncState.dbValue,
      };

  factory BottleMovement.fromDbMap(Map<String, Object?> map) {
    return BottleMovement(
      id: map['id']!.toString(),
      clientId: (map['client_id'] ?? '').toString(),
      clientName: (map['client_name'] ?? '').toString(),
      type: BottleMovementType.fromApi(map['movement_type']?.toString()),
      fullOut: _asInt(map['full_out']),
      emptyIn: _asInt(map['empty_in']),
      notes: _nullable(map['notes']),
      occurredAt: _asDate(map['occurred_at']) ?? DateTime.now(),
      syncState: LocalSyncState.fromDb(map['sync_state']?.toString()),
    );
  }

  factory BottleMovement.fromApiJson(Map<String, dynamic> json) {
    return BottleMovement(
      id: (json['id'] ?? '').toString(),
      clientId: (json['clientId'] ?? json['client_id'] ?? '').toString(),
      clientName:
          (json['clientName'] ?? json['client_name'] ?? '').toString(),
      type: BottleMovementType.fromApi(
        json['type']?.toString() ?? json['movementType']?.toString(),
      ),
      fullOut: _asInt(json['fullOut'] ?? json['full_out']),
      emptyIn: _asInt(json['emptyIn'] ?? json['empty_in']),
      notes: _nullable(json['notes']),
      occurredAt:
          _asDate(json['occurredAt'] ?? json['occurred_at']) ?? DateTime.now(),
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

  static DateTime? _asDate(Object? value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString())?.toLocal();
  }
}
