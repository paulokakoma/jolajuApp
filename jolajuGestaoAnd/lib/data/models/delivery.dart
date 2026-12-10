import 'sync_state.dart';

enum DeliveryStatus {
  pendente('PENDENTE', 'Pendente'),
  emCurso('EM_CURSO', 'Em curso'),
  entregue('ENTREGUE', 'Entregue'),
  falhada('FALHADA', 'Falhada'),
  remarcada('REMARCADA', 'Remarcada');

  const DeliveryStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static DeliveryStatus fromApi(String? value) {
    final normalized = value?.toUpperCase().trim();
    return DeliveryStatus.values.firstWhere(
      (status) =>
          status.apiValue == normalized || status.name.toUpperCase() == normalized,
      orElse: () => DeliveryStatus.pendente,
    );
  }

  bool get isOpen =>
      this == DeliveryStatus.pendente || this == DeliveryStatus.emCurso;
}

class Delivery {
  const Delivery({
    required this.id,
    required this.orderId,
    required this.clientId,
    required this.clientName,
    required this.courierName,
    required this.status,
    required this.scheduledFor,
    required this.createdAt,
    required this.updatedAt,
    this.fullBottlesOut = 0,
    this.emptyBottlesIn = 0,
    this.amountCollected = 0,
    this.notes,
    this.syncState = LocalSyncState.synced,
  });

  final String id;
  final String orderId;
  final String clientId;
  final String clientName;
  final String courierName;
  final DeliveryStatus status;
  final DateTime scheduledFor;
  final int fullBottlesOut;
  final int emptyBottlesIn;
  final double amountCollected;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final LocalSyncState syncState;

  bool get isLate =>
      status.isOpen &&
      scheduledFor.isBefore(
        DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day),
      );

  Map<String, Object?> toDbMap() => {
        'id': id,
        'order_id': orderId,
        'client_id': clientId,
        'client_name': clientName,
        'courier_name': courierName,
        'status': status.apiValue,
        'scheduled_for': scheduledFor.toUtc().toIso8601String(),
        'full_bottles_out': fullBottlesOut,
        'empty_bottles_in': emptyBottlesIn,
        'amount_collected': amountCollected,
        'notes': notes,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'sync_state': syncState.dbValue,
      };

  factory Delivery.fromDbMap(Map<String, Object?> map) {
    return Delivery(
      id: map['id']!.toString(),
      orderId: (map['order_id'] ?? '').toString(),
      clientId: (map['client_id'] ?? '').toString(),
      clientName: (map['client_name'] ?? '').toString(),
      courierName: (map['courier_name'] ?? '').toString(),
      status: DeliveryStatus.fromApi(map['status']?.toString()),
      scheduledFor: _asDate(map['scheduled_for']) ?? DateTime.now(),
      fullBottlesOut: _asInt(map['full_bottles_out']),
      emptyBottlesIn: _asInt(map['empty_bottles_in']),
      amountCollected: _asDouble(map['amount_collected']),
      notes: _nullable(map['notes']),
      createdAt: _asDate(map['created_at']) ?? DateTime.now(),
      updatedAt: _asDate(map['updated_at']) ?? DateTime.now(),
      syncState: LocalSyncState.fromDb(map['sync_state']?.toString()),
    );
  }

  factory Delivery.fromApiJson(Map<String, dynamic> json) {
    final createdAt =
        _asDate(json['createdAt'] ?? json['created_at']) ?? DateTime.now();
    return Delivery(
      id: (json['id'] ?? '').toString(),
      orderId: (json['orderId'] ?? json['order_id'] ?? '').toString(),
      clientId: (json['clientId'] ?? json['client_id'] ?? '').toString(),
      clientName:
          (json['clientName'] ?? json['client_name'] ?? '').toString(),
      courierName:
          (json['courierName'] ?? json['courier_name'] ?? '').toString(),
      status: DeliveryStatus.fromApi(json['status']?.toString()),
      scheduledFor: _asDate(
            json['scheduledFor'] ?? json['scheduled_for'] ?? json['scheduledAt'],
          ) ??
          createdAt,
      fullBottlesOut: _asInt(
        json['fullBottlesOut'] ?? json['full_bottles_out'],
      ),
      emptyBottlesIn: _asInt(
        json['emptyBottlesIn'] ?? json['empty_bottles_in'],
      ),
      amountCollected:
          _asDouble(json['amountCollected'] ?? json['amount_collected']),
      notes: _nullable(json['notes']),
      createdAt: createdAt,
      updatedAt: _asDate(json['updatedAt'] ?? json['updated_at']) ?? createdAt,
      syncState: LocalSyncState.synced,
    );
  }

  Delivery copyWith({
    String? courierName,
    DeliveryStatus? status,
    DateTime? scheduledFor,
    int? fullBottlesOut,
    int? emptyBottlesIn,
    double? amountCollected,
    String? notes,
    DateTime? updatedAt,
    LocalSyncState? syncState,
  }) {
    return Delivery(
      id: id,
      orderId: orderId,
      clientId: clientId,
      clientName: clientName,
      courierName: courierName ?? this.courierName,
      status: status ?? this.status,
      scheduledFor: scheduledFor ?? this.scheduledFor,
      fullBottlesOut: fullBottlesOut ?? this.fullBottlesOut,
      emptyBottlesIn: emptyBottlesIn ?? this.emptyBottlesIn,
      amountCollected: amountCollected ?? this.amountCollected,
      notes: notes ?? this.notes,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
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

  static double _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static DateTime? _asDate(Object? value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString())?.toLocal();
  }
}
