enum DeliveryDeadline { onTime, expiring, expired }

enum DeliveryStatus {
  agendada('AGENDADA', 'Agendada'),
  emRota('EM_ROTA', 'Em rota'),
  concluida('CONCLUIDA', 'Concluída'),
  falhada('FALHADA', 'Falhada'),
  remarcada('REMARCADA', 'Remarcada'),
  parcial('PARCIAL', 'Parcial'),
  cancelada('CANCELADA', 'Cancelada');

  const DeliveryStatus(this.code, this.label);
  final String code;
  final String label;

  static DeliveryStatus fromCode(String? code) {
    return DeliveryStatus.values.firstWhere(
      (status) => status.code == code,
      orElse: () => DeliveryStatus.agendada,
    );
  }

  /// Converte o estado devolvido pela API (`DeliveryStatus` do backend).
  static DeliveryStatus fromServerCode(String? code) {
    return switch (code) {
      'PENDENTE' => DeliveryStatus.agendada,
      _ => fromCode(code),
    };
  }
}

class Delivery {
  const Delivery({
    required this.id,
    required this.code,
    required this.orderId,
    required this.clientId,
    required this.status,
    required this.scheduledAt,
    required this.bottlesDelivered,
    required this.bottlesCollected,
    required this.amountCollected,
    required this.createdAt,
    required this.updatedAt,
    required this.syncStatus,
    this.clientName = '',
    this.clientPhone = '',
    this.courierName = '',
    this.courierId,
    this.completedAt,
    this.notes,
  });

  final String id;
  final String code;
  final String orderId;
  final String clientId;
  final String clientName;
  final String clientPhone;
  final String courierName;
  final String? courierId;
  final DeliveryStatus status;
  final DateTime scheduledAt;
  final DateTime? completedAt;
  final int bottlesDelivered;
  final int bottlesCollected;
  final double amountCollected;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String syncStatus;

  bool get isOpen =>
      status == DeliveryStatus.agendada || status == DeliveryStatus.emRota;

  /// Prazo: a entrega expira às 23:59 do dia agendado (hora de Luanda); nas
  /// 24 h antes fica "A expirar".
  DeliveryDeadline deadlineAt(DateTime now) {
    final pending =
        status == DeliveryStatus.agendada ||
        status == DeliveryStatus.emRota ||
        status == DeliveryStatus.remarcada;
    if (!pending) return DeliveryDeadline.onTime;
    // Datas "em hora de Luanda" representadas em UTC deslocado.
    final day = scheduledAt.toUtc().add(const Duration(hours: 1));
    final end = DateTime.utc(
      day.year,
      day.month,
      day.day,
      23,
      59,
      59,
    ).subtract(const Duration(hours: 1));
    final clock = now.toUtc();
    if (clock.isAfter(end)) return DeliveryDeadline.expired;
    if (!clock.isBefore(end.subtract(const Duration(hours: 24)))) {
      return DeliveryDeadline.expiring;
    }
    return DeliveryDeadline.onTime;
  }

  DeliveryDeadline get deadline => deadlineAt(DateTime.now());

  factory Delivery.fromDbMap(Map<String, dynamic> map) {
    return Delivery(
      id: map['id'] as String,
      code: map['code'] as String? ?? '',
      orderId: map['order_id'] as String? ?? '',
      clientId: map['client_id'] as String? ?? '',
      clientName: map['client_name'] as String? ?? '',
      clientPhone: map['client_phone'] as String? ?? '',
      courierName: map['courier_name'] as String? ?? '',
      courierId: map['courier_id'] as String?,
      status: DeliveryStatus.fromCode(map['status'] as String?),
      scheduledAt:
          DateTime.tryParse(map['scheduled_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      completedAt: DateTime.tryParse(map['completed_at']?.toString() ?? ''),
      bottlesDelivered: (map['bottles_delivered'] as int?) ?? 0,
      bottlesCollected: (map['bottles_collected'] as int?) ?? 0,
      amountCollected: (map['amount_collected'] as num?)?.toDouble() ?? 0,
      notes: map['notes'] as String?,
      createdAt:
          DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      updatedAt:
          DateTime.tryParse(map['updated_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      syncStatus: map['sync_status'] as String? ?? 'PENDENTE',
    );
  }

  Map<String, dynamic> toDbMap() => {
    'id': id,
    'code': code,
    'order_id': orderId,
    'client_id': clientId,
    'client_name': clientName,
    'client_phone': clientPhone,
    'courier_name': courierName,
    'courier_id': courierId,
    'status': status.code,
    'scheduled_at': scheduledAt.toUtc().toIso8601String(),
    'completed_at': completedAt?.toUtc().toIso8601String(),
    'bottles_delivered': bottlesDelivered,
    'bottles_collected': bottlesCollected,
    'amount_collected': amountCollected,
    'notes': notes,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'sync_status': syncStatus,
  };
}
