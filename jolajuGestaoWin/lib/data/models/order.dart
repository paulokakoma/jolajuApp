enum OrderStatus {
  nova('NOVA', 'Nova'),
  confirmada('CONFIRMADA', 'Confirmada'),
  emPreparacao('EM_PREPARACAO', 'Em preparação'),
  emEntrega('EM_ENTREGA', 'Em entrega'),
  concluida('CONCLUIDA', 'Concluída'),
  cancelada('CANCELADA', 'Cancelada');

  const OrderStatus(this.code, this.label);
  final String code;
  final String label;

  static OrderStatus fromCode(String? code) {
    return OrderStatus.values.firstWhere(
      (status) => status.code == code,
      orElse: () => OrderStatus.nova,
    );
  }

  /// Converte o estado devolvido pela API (`OrderStatus` do backend).
  static OrderStatus fromServerCode(String? code) {
    return switch (code) {
      'RASCUNHO' => OrderStatus.nova,
      'EM_ROTA' => OrderStatus.emEntrega,
      _ => fromCode(code),
    };
  }
}

class Order {
  const Order({
    required this.id,
    required this.code,
    required this.clientId,
    required this.status,
    required this.description,
    required this.bottlesFull,
    required this.bottlesEmpty,
    required this.totalAmount,
    required this.createdAt,
    required this.updatedAt,
    required this.syncStatus,
    this.clientName = '',
    this.clientPhone = '',
    this.notes,
    this.deliveryId,
  });

  final String id;
  final String code;
  final String clientId;
  final String clientName;
  final String clientPhone;
  final OrderStatus status;
  final String description;
  final int bottlesFull;
  final int bottlesEmpty;
  final double totalAmount;
  final String? notes;
  final String? deliveryId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String syncStatus;

  bool get isPendingSync => syncStatus == 'PENDENTE' || syncStatus == 'REJEITADO';

  factory Order.fromDbMap(Map<String, dynamic> map) {
    return Order(
      id: map['id'] as String,
      code: map['code'] as String? ?? '',
      clientId: map['client_id'] as String? ?? '',
      clientName: map['client_name'] as String? ?? '',
      clientPhone: map['client_phone'] as String? ?? '',
      status: OrderStatus.fromCode(map['status'] as String?),
      description: map['description'] as String? ?? '',
      bottlesFull: (map['bottles_full'] as int?) ?? 0,
      bottlesEmpty: (map['bottles_empty'] as int?) ?? 0,
      totalAmount: (map['total_amount'] as num?)?.toDouble() ?? 0,
      notes: map['notes'] as String?,
      deliveryId: map['delivery_id'] as String?,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      updatedAt: DateTime.tryParse(map['updated_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      syncStatus: map['sync_status'] as String? ?? 'PENDENTE',
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'code': code,
        'client_id': clientId,
        'client_name': clientName,
        'client_phone': clientPhone,
        'status': status.code,
        'description': description,
        'bottles_full': bottlesFull,
        'bottles_empty': bottlesEmpty,
        'total_amount': totalAmount,
        'notes': notes,
        'delivery_id': deliveryId,
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'sync_status': syncStatus,
      };
}
