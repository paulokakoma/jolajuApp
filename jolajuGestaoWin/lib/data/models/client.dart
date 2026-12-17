enum ClientStatus {
  prospecto('PROSPECTO', 'Prospecto'),
  interessado('INTERESSADO', 'Interessado'),
  ativo('ATIVO', 'Ativo'),
  inativo('INATIVO', 'Inativo');

  const ClientStatus(this.code, this.label);
  final String code;
  final String label;

  static ClientStatus fromCode(String? code) {
    return ClientStatus.values.firstWhere(
      (status) => status.code == code,
      orElse: () => ClientStatus.prospecto,
    );
  }
}

enum ClientSource {
  portaAPorta('PORTA_A_PORTA', 'Porta-a-porta'),
  api('API', 'API'),
  windows('WINDOWS', 'Windows'),
  androidGestao('ANDROID_GESTAO', 'Android Gestão'),
  androidEntregador('ANDROID_ENTREGADOR', 'Android Entregador'),
  whatsapp('WHATSAPP', 'WhatsApp');

  const ClientSource(this.code, this.label);
  final String code;
  final String label;

  static ClientSource fromCode(String? code) {
    return ClientSource.values.firstWhere(
      (source) => source.code == code,
      orElse: () => ClientSource.windows,
    );
  }
}

/// Centralidade da Caála: a única área servida. As moradas seguem o formato
/// da app do Entregador: Quadra + Casa (moradia/duplex) ou Quadra + Prédio +
/// Apartamento.
abstract final class Caala {
  static const String name = 'Centralidade da Caála';

  /// As quadras são numeradas (1, 2, 3…).
  static bool isValidQuadra(String value) {
    final n = int.tryParse(value.trim());
    return n != null && n > 0;
  }
}

enum ResidenceType {
  casa('CASA', 'Moradia Simplex'),
  duplex('DUPLEX', 'Duplex'),
  predio('PREDIO', 'Prédio'),
  // Valores antigos, só para ler registos já existentes.
  apartamento('APARTAMENTO', 'Prédio'),
  condominio('CONDOMINIO', 'Condomínio'),
  outro('OUTRO', 'Outro');

  /// Tipos que se podem escolher ao registar um cliente.
  static const List<ResidenceType> choices = [casa, duplex, predio];

  /// Prédio: Quadra, Prédio e Apartamento. Os outros: Quadra e Casa.
  bool get isBuilding => this == predio || this == apartamento;

  const ResidenceType(this.code, this.label);
  final String code;
  final String label;

  static ResidenceType fromCode(String? code) {
    return ResidenceType.values.firstWhere(
      (type) => type.code == code,
      orElse: () => ResidenceType.casa,
    );
  }
}

class Client {
  const Client({
    required this.id,
    required this.code,
    required this.name,
    required this.phone,
    required this.phoneRaw,
    required this.block,
    required this.residenceType,
    required this.locationReference,
    required this.status,
    required this.source,
    required this.consentOperational,
    required this.consentMarketing,
    required this.createdAt,
    required this.updatedAt,
    required this.syncStatus,
    this.building,
    this.apartment,
    this.notes,
    this.consentVersion,
    this.registeredBy,
    this.campaignId,
    this.customerType,
    this.inactiveAt,
  });

  final String id;
  final String code;
  final String name;
  final String phone;
  final String phoneRaw;
  final String block;
  final ResidenceType residenceType;
  final String? building;
  final String? apartment;
  final String locationReference;
  final String? notes;
  final ClientStatus status;
  final ClientSource source;
  final String? campaignId;
  final String? registeredBy;
  final String? customerType;
  final bool consentOperational;
  final bool consentMarketing;
  final String? consentVersion;
  final DateTime? inactiveAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String syncStatus;

  bool get isActive => status == ClientStatus.ativo;
  bool get isPendingSync =>
      syncStatus == 'PENDENTE' || syncStatus == 'REJEITADO';
  bool get isSynced => syncStatus == 'ACEITE' || syncStatus == 'SINCRONIZADO';

  /// "Quadra B · Prédio 14 · Apt 302" ou "Quadra A · Casa 12".
  String get addressLine {
    final quadra = block.trim().length <= 3 ? 'Quadra ${block.trim()}' : block;
    final number = building?.trim() ?? '';
    if (residenceType.isBuilding) {
      return [
        quadra,
        if (number.isNotEmpty) 'Prédio $number',
        if (apartment != null && apartment!.trim().isNotEmpty)
          'Apt ${apartment!.trim()}',
      ].join(' · ');
    }
    return [quadra, if (number.isNotEmpty) 'Casa $number'].join(' · ');
  }

  factory Client.fromApiJson(Map<String, dynamic> json) {
    return Client(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      phoneRaw: json['phoneRaw']?.toString() ?? json['phone']?.toString() ?? '',
      block: json['block']?.toString() ?? '',
      residenceType: ResidenceType.fromCode(json['residenceType']?.toString()),
      building: json['building']?.toString(),
      apartment: json['apartment']?.toString(),
      locationReference: json['locationReference']?.toString() ?? '',
      notes: json['notes']?.toString(),
      status: ClientStatus.fromCode(json['status']?.toString()),
      source: ClientSource.fromCode(json['source']?.toString()),
      campaignId: json['campaignId']?.toString(),
      customerType: json['customerType']?.toString(),
      registeredBy: json['registeredBy']?.toString(),
      consentOperational: json['consentOperational'] == true,
      consentMarketing: json['consentMarketing'] == true,
      consentVersion: json['consentVersion']?.toString(),
      inactiveAt: _parseDate(json['inactiveAt']),
      createdAt: _parseDate(json['createdAt']) ?? DateTime.now().toUtc(),
      updatedAt: _parseDate(json['updatedAt']) ?? DateTime.now().toUtc(),
      syncStatus: 'ACEITE',
    );
  }

  factory Client.fromDbMap(Map<String, dynamic> map) {
    return Client(
      id: map['id'] as String,
      code: map['code'] as String? ?? '',
      name: map['name'] as String? ?? '',
      phone: map['phone'] as String? ?? '',
      phoneRaw: map['phone_raw'] as String? ?? '',
      block: map['block'] as String? ?? '',
      residenceType: ResidenceType.fromCode(map['residence_type'] as String?),
      building: map['building'] as String?,
      apartment: map['apartment'] as String?,
      locationReference: map['location_reference'] as String? ?? '',
      notes: map['notes'] as String?,
      status: ClientStatus.fromCode(map['status'] as String?),
      source: ClientSource.fromCode(map['source'] as String?),
      campaignId: map['campaign_id'] as String?,
      customerType: map['customer_type'] as String?,
      registeredBy: map['registered_by'] as String?,
      consentOperational: (map['consent_operational'] as int? ?? 0) == 1,
      consentMarketing: (map['consent_marketing'] as int? ?? 0) == 1,
      consentVersion: map['consent_version'] as String?,
      inactiveAt: _parseDate(map['inactive_at']),
      createdAt: _parseDate(map['created_at']) ?? DateTime.now().toUtc(),
      updatedAt: _parseDate(map['updated_at']) ?? DateTime.now().toUtc(),
      syncStatus: map['sync_status'] as String? ?? 'PENDENTE',
    );
  }

  Map<String, dynamic> toDbMap() => {
    'id': id,
    'code': code,
    'name': name,
    'phone': phone,
    'phone_raw': phoneRaw,
    'block': block,
    'residence_type': residenceType.code,
    'building': building,
    'apartment': apartment,
    'location_reference': locationReference,
    'notes': notes,
    'status': status.code,
    'source': source.code,
    'campaign_id': campaignId,
    'customer_type': customerType,
    'registered_by': registeredBy,
    'consent_operational': consentOperational ? 1 : 0,
    'consent_marketing': consentMarketing ? 1 : 0,
    'consent_version': consentVersion,
    'inactive_at': inactiveAt?.toUtc().toIso8601String(),
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'sync_status': syncStatus,
  };

  /// Corpo aceite por `POST /api/v1/clients`.
  Map<String, dynamic> toCreateApiJson() => {
    'name': name,
    'phone': phoneRaw,
    'block': block,
    'residenceType': residenceType.code,
    if (building != null && building!.isNotEmpty) 'building': building,
    if (apartment != null && apartment!.isNotEmpty) 'apartment': apartment,
    'locationReference': locationReference,
    if (notes != null && notes!.isNotEmpty) 'notes': notes,
    'status': status.code,
    'source': ClientSource.windows.code,
    if (campaignId != null) 'campaignId': campaignId,
    'consentOperational': consentOperational,
    'consentMarketing': consentMarketing,
    'consentVersion': consentVersion ?? 'v1',
  };
}

DateTime? _parseDate(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}
