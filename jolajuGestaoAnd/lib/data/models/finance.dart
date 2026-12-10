import 'sync_state.dart';

enum FinanceMovementType {
  entrada('ENTRADA', 'Entrada'),
  saida('SAIDA', 'Saída');

  const FinanceMovementType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static FinanceMovementType fromApi(String? value) {
    final normalized = value?.toUpperCase().trim();
    return FinanceMovementType.values.firstWhere(
      (type) =>
          type.apiValue == normalized || type.name.toUpperCase() == normalized,
      orElse: () => FinanceMovementType.entrada,
    );
  }
}

enum PaymentMethod {
  dinheiro('DINHEIRO', 'Dinheiro'),
  multicaxa('MULTICAXA', 'Multicaxa'),
  transferencia('TRANSFERENCIA', 'Transferência'),
  outro('OUTRO', 'Outro');

  const PaymentMethod(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PaymentMethod fromApi(String? value) {
    final normalized = value?.toUpperCase().trim();
    return PaymentMethod.values.firstWhere(
      (method) =>
          method.apiValue == normalized || method.name.toUpperCase() == normalized,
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

  const PayableStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PayableStatus fromApi(String? value) {
    final normalized = value?.toUpperCase().trim();
    return PayableStatus.values.firstWhere(
      (status) =>
          status.apiValue == normalized || status.name.toUpperCase() == normalized,
      orElse: () => PayableStatus.pendente,
    );
  }
}

class FinanceMovement {
  const FinanceMovement({
    required this.id,
    required this.type,
    required this.amount,
    required this.category,
    required this.description,
    required this.paymentMethod,
    required this.occurredAt,
    required this.createdAt,
    this.reference,
    this.clientId,
    this.orderId,
    this.payableId,
    this.syncState = LocalSyncState.synced,
  });

  final String id;
  final FinanceMovementType type;
  final double amount;
  final String category;
  final String description;
  final PaymentMethod paymentMethod;
  final String? reference;
  final String? clientId;
  final String? orderId;
  final String? payableId;
  final DateTime occurredAt;
  final DateTime createdAt;
  final LocalSyncState syncState;

  double get signedAmount =>
      type == FinanceMovementType.entrada ? amount : -amount;

  Map<String, Object?> toDbMap() => {
        'id': id,
        'movement_type': type.apiValue,
        'amount': amount,
        'category': category,
        'description': description,
        'payment_method': paymentMethod.apiValue,
        'reference': reference,
        'client_id': clientId,
        'order_id': orderId,
        'payable_id': payableId,
        'occurred_at': occurredAt.toUtc().toIso8601String(),
        'created_at': createdAt.toUtc().toIso8601String(),
        'sync_state': syncState.dbValue,
      };

  factory FinanceMovement.fromDbMap(Map<String, Object?> map) {
    return FinanceMovement(
      id: map['id']!.toString(),
      type: FinanceMovementType.fromApi(map['movement_type']?.toString()),
      amount: _asDouble(map['amount']),
      category: (map['category'] ?? '').toString(),
      description: (map['description'] ?? '').toString(),
      paymentMethod:
          PaymentMethod.fromApi(map['payment_method']?.toString()),
      reference: _nullable(map['reference']),
      clientId: _nullable(map['client_id']),
      orderId: _nullable(map['order_id']),
      payableId: _nullable(map['payable_id']),
      occurredAt: _asDate(map['occurred_at']) ?? DateTime.now(),
      createdAt: _asDate(map['created_at']) ?? DateTime.now(),
      syncState: LocalSyncState.fromDb(map['sync_state']?.toString()),
    );
  }

  factory FinanceMovement.fromApiJson(Map<String, dynamic> json) {
    final occurred =
        _asDate(json['occurredAt'] ?? json['occurred_at']) ?? DateTime.now();
    return FinanceMovement(
      id: (json['id'] ?? json['movementId'] ?? '').toString(),
      type: FinanceMovementType.fromApi(
        json['type']?.toString() ?? json['movementType']?.toString(),
      ),
      amount: _asDouble(json['amount']),
      category: (json['category'] ?? json['categoryId'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      paymentMethod: PaymentMethod.fromApi(
        json['paymentMethod']?.toString() ?? json['payment_method']?.toString(),
      ),
      reference: _nullable(json['reference']),
      clientId: _nullable(json['clientId'] ?? json['client_id']),
      orderId: _nullable(json['orderId'] ?? json['order_id']),
      payableId: _nullable(json['payableId'] ?? json['payable_id']),
      occurredAt: occurred,
      createdAt: _asDate(json['createdAt'] ?? json['created_at']) ?? occurred,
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

class Payable {
  const Payable({
    required this.id,
    required this.name,
    required this.payee,
    required this.category,
    required this.amount,
    required this.dueDate,
    required this.alertDate,
    required this.status,
    required this.recurrence,
    required this.updatedAt,
    this.notes,
    this.syncState = LocalSyncState.synced,
  });

  final String id;
  final String name;
  final String payee;
  final String category;
  final double amount;
  final DateTime dueDate;
  final DateTime alertDate;
  final PayableStatus status;
  final String recurrence;
  final String? notes;
  final DateTime updatedAt;
  final LocalSyncState syncState;

  bool get isOpen =>
      status != PayableStatus.paga && status != PayableStatus.cancelada;

  bool get isOverdue =>
      isOpen &&
      dueDate.isBefore(
        DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day),
      );

  bool get isAlertToday {
    if (!isOpen) return false;
    final now = DateTime.now();
    return alertDate.year == now.year &&
        alertDate.month == now.month &&
        alertDate.day == now.day;
  }

  String get recurrenceLabel => switch (recurrence.toUpperCase()) {
        'MENSAL' => 'Mensal',
        'TRIMESTRAL' => 'Trimestral',
        'SEMESTRAL' => 'Semestral',
        'ANUAL' => 'Anual',
        'NENHUMA' => 'Pontual',
        _ => recurrence,
      };

  Map<String, Object?> toDbMap() => {
        'id': id,
        'name': name,
        'payee': payee,
        'category': category,
        'amount': amount,
        'due_date': dueDate.toUtc().toIso8601String(),
        'alert_date': alertDate.toUtc().toIso8601String(),
        'status': status.apiValue,
        'recurrence': recurrence,
        'notes': notes,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'sync_state': syncState.dbValue,
      };

  factory Payable.fromDbMap(Map<String, Object?> map) {
    return Payable(
      id: map['id']!.toString(),
      name: (map['name'] ?? '').toString(),
      payee: (map['payee'] ?? '').toString(),
      category: (map['category'] ?? '').toString(),
      amount: _asDouble(map['amount']),
      dueDate: _asDate(map['due_date']) ?? DateTime.now(),
      alertDate: _asDate(map['alert_date']) ?? DateTime.now(),
      status: PayableStatus.fromApi(map['status']?.toString()),
      recurrence: (map['recurrence'] ?? 'NENHUMA').toString(),
      notes: _nullable(map['notes']),
      updatedAt: _asDate(map['updated_at']) ?? DateTime.now(),
      syncState: LocalSyncState.fromDb(map['sync_state']?.toString()),
    );
  }

  factory Payable.fromApiJson(Map<String, dynamic> json) {
    final due = _asDate(json['dueDate'] ?? json['due_date']) ?? DateTime.now();
    return Payable(
      id: (json['id'] ?? json['payableId'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      payee: (json['payee'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      amount: _asDouble(
        json['amount'] ?? json['expectedAmount'] ?? json['estimatedAmount'],
      ),
      dueDate: due,
      alertDate:
          _asDate(json['alertDate'] ?? json['alert_date']) ??
              due.subtract(const Duration(days: 3)),
      status: PayableStatus.fromApi(json['status']?.toString()),
      recurrence:
          (json['recurrence'] ?? json['payableType'] ?? 'NENHUMA').toString(),
      notes: _nullable(json['notes']),
      updatedAt:
          _asDate(json['updatedAt'] ?? json['updated_at']) ?? DateTime.now(),
    );
  }

  Payable copyWith({
    PayableStatus? status,
    DateTime? updatedAt,
    LocalSyncState? syncState,
  }) {
    return Payable(
      id: id,
      name: name,
      payee: payee,
      category: category,
      amount: amount,
      dueDate: dueDate,
      alertDate: alertDate,
      status: status ?? this.status,
      recurrence: recurrence,
      notes: notes,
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

class FinanceSummary {
  const FinanceSummary({
    required this.balance,
    required this.monthIncome,
    required this.monthExpense,
    required this.pendingPayables,
    required this.overduePayables,
  });

  final double balance;
  final double monthIncome;
  final double monthExpense;
  final int pendingPayables;
  final int overduePayables;

  double get monthBalance => monthIncome - monthExpense;
}
