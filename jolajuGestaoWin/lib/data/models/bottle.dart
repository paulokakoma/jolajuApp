enum BottleState {
  cheio('CHEIO', 'Cheio'),
  vazio('VAZIO', 'Vazio'),
  danificado('DANIFICADO', 'Danificado');

  const BottleState(this.code, this.label);
  final String code;
  final String label;

  static BottleState fromCode(String? code) {
    return BottleState.values.firstWhere(
      (state) => state.code == code,
      orElse: () => BottleState.cheio,
    );
  }
}

enum HolderType {
  armazem('ARMAZEM', 'Armazém'),
  entregador('ENTREGADOR', 'Entregador'),
  cliente('CLIENTE', 'Cliente');

  const HolderType(this.code, this.label);
  final String code;
  final String label;

  static HolderType fromCode(String? code) {
    return HolderType.values.firstWhere(
      (type) => type.code == code,
      orElse: () => HolderType.armazem,
    );
  }
}

class BottleBalance {
  const BottleBalance({
    required this.id,
    required this.holderType,
    required this.holderId,
    required this.holderName,
    required this.fullCount,
    required this.emptyCount,
    required this.damagedCount,
    required this.updatedAt,
  });

  final String id;
  final HolderType holderType;
  final String holderId;
  final String holderName;
  final int fullCount;
  final int emptyCount;
  final int damagedCount;
  final DateTime updatedAt;

  int get total => fullCount + emptyCount + damagedCount;

  factory BottleBalance.fromDbMap(Map<String, dynamic> map) {
    return BottleBalance(
      id: map['id'] as String,
      holderType: HolderType.fromCode(map['holder_type'] as String?),
      holderId: map['holder_id'] as String? ?? '',
      holderName: map['holder_name'] as String? ?? '',
      fullCount: (map['full_count'] as int?) ?? 0,
      emptyCount: (map['empty_count'] as int?) ?? 0,
      damagedCount: (map['damaged_count'] as int?) ?? 0,
      updatedAt: DateTime.tryParse(map['updated_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'holder_type': holderType.code,
        'holder_id': holderId,
        'holder_name': holderName,
        'full_count': fullCount,
        'empty_count': emptyCount,
        'damaged_count': damagedCount,
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };
}

class BottleMovement {
  const BottleMovement({
    required this.id,
    required this.quantity,
    required this.state,
    required this.fromHolderType,
    required this.fromHolderName,
    required this.toHolderType,
    required this.toHolderName,
    required this.occurredAt,
    required this.syncStatus,
    this.bottleCode,
    this.notes,
  });

  final String id;
  final String? bottleCode;
  final int quantity;
  final BottleState state;
  final HolderType fromHolderType;
  final String fromHolderName;
  final HolderType toHolderType;
  final String toHolderName;
  final DateTime occurredAt;
  final String? notes;
  final String syncStatus;

  factory BottleMovement.fromDbMap(Map<String, dynamic> map) {
    return BottleMovement(
      id: map['id'] as String,
      bottleCode: map['bottle_code'] as String?,
      quantity: (map['quantity'] as int?) ?? 1,
      state: BottleState.fromCode(map['state'] as String?),
      fromHolderType: HolderType.fromCode(map['from_holder_type'] as String?),
      fromHolderName: map['from_holder_name'] as String? ?? '',
      toHolderType: HolderType.fromCode(map['to_holder_type'] as String?),
      toHolderName: map['to_holder_name'] as String? ?? '',
      occurredAt: DateTime.tryParse(map['occurred_at']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      notes: map['notes'] as String?,
      syncStatus: map['sync_status'] as String? ?? 'PENDENTE',
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'bottle_code': bottleCode,
        'quantity': quantity,
        'state': state.code,
        'from_holder_type': fromHolderType.code,
        'from_holder_name': fromHolderName,
        'to_holder_type': toHolderType.code,
        'to_holder_name': toHolderName,
        'occurred_at': occurredAt.toUtc().toIso8601String(),
        'notes': notes,
        'sync_status': syncStatus,
      };
}
