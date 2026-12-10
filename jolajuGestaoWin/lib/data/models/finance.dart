enum MovementType {
  entrada('ENTRADA', 'Entrada'),
  saida('SAIDA', 'Saída');

  const MovementType(this.code, this.label);
  final String code;
  final String label;

  static MovementType fromCode(String? code) {
    return MovementType.values.firstWhere(
      (type) => type.code == code,
      orElse: () => MovementType.entrada,
    );
  }
}

enum PaymentMethod {
  dinheiro('DINHEIRO', 'Dinheiro'),
  multicaixa('MULTICAIXA', 'Multicaixa'),
  transferencia('TRANSFERENCIA', 'Transferência'),
  outro('OUTRO', 'Outro');

  const PaymentMethod(this.code, this.label);
  final String code;
  final String label;

  static PaymentMethod fromCode(String? code) {
    return PaymentMethod.values.firstWhere(
      (method) => method.code == code,
      orElse: () => PaymentMethod.dinheiro,
    );
  }
}

enum PayableStatus {
  pendente('PENDENTE', 'Pendente'),
  aVencer('A_VENCER', 'A vencer'),
  vencida('VENCIDA', 'Vencida'),
  paga('PAGA', 'Paga'),
  cancelada('CANCELADA', 'Cancelada');

  const PayableStatus(this.code, this.label);
  final String code;
  final String label;

  static PayableStatus fromCode(String? code) {
    return PayableStatus.values.firstWhere(
      (status) => status.code == code,
      orElse: () => PayableStatus.pendente,
    );
  }
}

enum PayableType {
  pontual('PONTUAL', 'Pontual'),
  fixa('FIXA', 'Fixa'),
  variavel('VARIAVEL', 'Variável');

  const PayableType(this.code, this.label);
  final String code;
  final String label;

  static PayableType fromCode(String? code) {
    return PayableType.values.firstWhere(
      (type) => type.code == code,
      orElse: () => PayableType.pontual,
    );
  }
}

class FinanceMovement {
  const FinanceMovement({
    required this.id,
    required this.type,
    required this.amount,
    required this.occurredAt,
    required this.category,
    required this.description,
    required this.paymentMethod,
    required this.responsible,
    required this.createdOffline,
    required this.syncStatus,
    this.reference,
    this.clientId,
    this.orderId,
    this.payableId,
    this.notes,
    this.createdAt,
  });

  final String id;
  final MovementType type;
  final double amount;
  final DateTime occurredAt;
  final String category;
  final String description;
  final PaymentMethod paymentMethod;
  final String? reference;
  final String responsible;
  final String? clientId;
  final String? orderId;
  final String? payableId;
  final String? notes;
  final bool createdOffline;
  final String syncStatus;
  final DateTime? createdAt;

  bool get isEntrada => type == MovementType.entrada;

  factory FinanceMovement.fromDbMap(Map<String, dynamic> map) {
    return FinanceMovement(
      id: map['id'] as String,
      type: MovementType.fromCode(map['movement_type'] as String?),
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      occurredAt: DateTime.tryParse(map['occurred_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      category: map['category'] as String? ?? '',
      description: map['description'] as String? ?? '',
      paymentMethod: PaymentMethod.fromCode(map['payment_method'] as String?),
      reference: map['reference'] as String?,
      responsible: map['responsible'] as String? ?? '',
      clientId: map['client_id'] as String?,
      orderId: map['order_id'] as String?,
      payableId: map['payable_id'] as String?,
      notes: map['notes'] as String?,
      createdOffline: (map['created_offline'] as int? ?? 0) == 1,
      syncStatus: map['sync_status'] as String? ?? 'PENDENTE',
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'movement_type': type.code,
        'amount': amount,
        'occurred_at': occurredAt.toUtc().toIso8601String(),
        'category': category,
        'description': description,
        'payment_method': paymentMethod.code,
        'reference': reference,
        'responsible': responsible,
        'client_id': clientId,
        'order_id': orderId,
        'payable_id': payableId,
        'notes': notes,
        'created_offline': createdOffline ? 1 : 0,
        'sync_status': syncStatus,
        'created_at':
            (createdAt ?? DateTime.now().toUtc()).toUtc().toIso8601String(),
      };
}

class Payable {
  const Payable({
    required this.id,
    required this.name,
    required this.payee,
    required this.category,
    required this.payableType,
    required this.estimatedAmount,
    required this.dueDate,
    required this.alertDate,
    required this.status,
    required this.paidAmount,
    required this.createdAt,
    required this.syncStatus,
    this.recurrence = 'NENHUMA',
    this.notes,
    this.templateId,
  });

  /// Linha local = ocorrência a pagar. Para contas vindas do servidor, [id] é o
  /// id da ocorrência e [templateId] o id da conta (`payables` no backend).
  final String id;
  final String? templateId;
  final String name;
  final String payee;
  final String category;
  final PayableType payableType;
  final double estimatedAmount;
  final DateTime dueDate;
  final DateTime alertDate;
  final PayableStatus status;
  final double paidAmount;
  final String recurrence;
  final String? notes;
  final DateTime createdAt;
  final String syncStatus;

  double get outstanding =>
      (estimatedAmount - paidAmount).clamp(0.0, double.infinity).toDouble();

  bool get isOverdue {
    if (status == PayableStatus.paga || status == PayableStatus.cancelada) {
      return false;
    }
    return DateTime.now().toUtc().isAfter(dueDate.toUtc());
  }

  /// Estado calculado a partir das datas, sem alterar o registo.
  PayableStatus get effectiveStatus {
    if (status == PayableStatus.paga || status == PayableStatus.cancelada) {
      return status;
    }
    final now = DateTime.now().toUtc();
    if (now.isAfter(dueDate.toUtc())) return PayableStatus.vencida;
    if (!now.isBefore(alertDate.toUtc())) return PayableStatus.aVencer;
    return PayableStatus.pendente;
  }

  factory Payable.fromDbMap(Map<String, dynamic> map) {
    return Payable(
      id: map['id'] as String,
      name: map['name'] as String? ?? '',
      payee: map['payee'] as String? ?? '',
      category: map['category'] as String? ?? '',
      payableType: PayableType.fromCode(map['payable_type'] as String?),
      estimatedAmount: (map['estimated_amount'] as num?)?.toDouble() ?? 0,
      dueDate: DateTime.tryParse(map['due_date']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      alertDate: DateTime.tryParse(map['alert_date']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      status: PayableStatus.fromCode(map['status'] as String?),
      paidAmount: (map['paid_amount'] as num?)?.toDouble() ?? 0,
      recurrence: map['recurrence'] as String? ?? 'NENHUMA',
      notes: map['notes'] as String?,
      templateId: map['payable_id'] as String?,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      syncStatus: map['sync_status'] as String? ?? 'PENDENTE',
    );
  }

  /// Id da conta no servidor (para contas criadas localmente coincide com [id]).
  String get serverPayableId => templateId ?? id;

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'payable_id': templateId,
        'name': name,
        'payee': payee,
        'category': category,
        'payable_type': payableType.code,
        'estimated_amount': estimatedAmount,
        'due_date': dueDate.toUtc().toIso8601String(),
        'alert_date': alertDate.toUtc().toIso8601String(),
        'status': status.code,
        'paid_amount': paidAmount,
        'recurrence': recurrence,
        'notes': notes,
        'created_at': createdAt.toUtc().toIso8601String(),
        'sync_status': syncStatus,
      };
}
