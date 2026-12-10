import 'sync_state.dart';

enum OrderStatus {
  rascunho('RASCUNHO', 'Rascunho'),
  confirmada('CONFIRMADA', 'Confirmada'),
  emPreparacao('EM_PREPARACAO', 'Em preparação'),
  emEntrega('EM_ENTREGA', 'Em entrega'),
  concluida('CONCLUIDA', 'Concluída'),
  cancelada('CANCELADA', 'Cancelada');

  const OrderStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static OrderStatus fromApi(String? value) {
    final normalized = value?.toUpperCase().trim();
    return OrderStatus.values.firstWhere(
      (status) =>
          status.apiValue == normalized || status.name.toUpperCase() == normalized,
      orElse: () => OrderStatus.rascunho,
    );
  }

  bool get isOpen =>
      this != OrderStatus.concluida && this != OrderStatus.cancelada;
}

class Order {
  const Order({
    required this.id,
    required this.code,
    required this.clientId,
    required this.clientName,
    required this.status,
    required this.totalAmount,
    required this.itemSummary,
    required this.scheduledFor,
    required this.createdAt,
    required this.updatedAt,
    this.notes,
    this.syncState = LocalSyncState.synced,
  });

  final String id;
  final String code;
  final String clientId;
  final String clientName;
  final OrderStatus status;
  final double totalAmount;
  final String itemSummary;
  final DateTime scheduledFor;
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
        'code': code,
        'client_id': clientId,
        'client_name': clientName,
        'status': status.apiValue,
        'total_amount': totalAmount,
        'item_summary': itemSummary,
        'scheduled_for': scheduledFor.toUtc().toIso8601String(),
        'notes': notes,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'sync_state': syncState.dbValue,
      };

  factory Order.fromDbMap(Map<String, Object?> map) {
    return Order(
      id: map['id']!.toString(),
      code: (map['code'] ?? '').toString(),
      clientId: (map['client_id'] ?? '').toString(),
      clientName: (map['client_name'] ?? '').toString(),
      status: OrderStatus.fromApi(map['status']?.toString()),
      totalAmount: _asDouble(map['total_amount']),
      itemSummary: (map['item_summary'] ?? '').toString(),
      scheduledFor: _asDate(map['scheduled_for']) ?? DateTime.now(),
      notes: _nullable(map['notes']),
      createdAt: _asDate(map['created_at']) ?? DateTime.now(),
      updatedAt: _asDate(map['updated_at']) ?? DateTime.now(),
      syncState: LocalSyncState.fromDb(map['sync_state']?.toString()),
    );
  }

  factory Order.fromApiJson(Map<String, dynamic> json) {
    final createdAt =
        _asDate(json['createdAt'] ?? json['created_at']) ?? DateTime.now();
    return Order(
      id: (json['id'] ?? '').toString(),
      code: (json['code'] ?? '').toString(),
      clientId: (json['clientId'] ?? json['client_id'] ?? '').toString(),
      clientName:
          (json['clientName'] ?? json['client_name'] ?? '').toString(),
      status: OrderStatus.fromApi(json['status']?.toString()),
      totalAmount:
          _asDouble(json['totalAmount'] ?? json['total_amount'] ?? json['amount']),
      itemSummary:
          (json['itemSummary'] ?? json['item_summary'] ?? json['items'] ?? '')
              .toString(),
      scheduledFor: _asDate(
            json['scheduledFor'] ??
                json['scheduled_for'] ??
                json['scheduledAt'],
          ) ??
          createdAt,
      notes: _nullable(json['notes']),
      createdAt: createdAt,
      updatedAt: _asDate(json['updatedAt'] ?? json['updated_at']) ?? createdAt,
      syncState: LocalSyncState.synced,
    );
  }

  Order copyWith({
    String? code,
    OrderStatus? status,
    double? totalAmount,
    String? itemSummary,
    DateTime? scheduledFor,
    String? notes,
    DateTime? updatedAt,
    LocalSyncState? syncState,
  }) {
    return Order(
      id: id,
      code: code ?? this.code,
      clientId: clientId,
      clientName: clientName,
      status: status ?? this.status,
      totalAmount: totalAmount ?? this.totalAmount,
      itemSummary: itemSummary ?? this.itemSummary,
      scheduledFor: scheduledFor ?? this.scheduledFor,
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

  static double _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static DateTime? _asDate(Object? value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString())?.toLocal();
  }
}
