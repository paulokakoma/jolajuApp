import '../../core/utils/formatters.dart';
import '../../core/utils/phone_normalizer.dart';
import 'sync_state.dart';

enum ClientStatus {
  prospecto('PROSPECTO', 'Prospeto'),
  interessado('INTERESSADO', 'Interessado'),
  ativo('ATIVO', 'Ativo'),
  inativo('INATIVO', 'Inativo');

  const ClientStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static ClientStatus fromApi(String? value) {
    final normalized = value?.toUpperCase().trim();
    return ClientStatus.values.firstWhere(
      (status) => status.apiValue == normalized ||
          status.name.toUpperCase() == normalized,
      orElse: () => ClientStatus.prospecto,
    );
  }
}

enum ResidenceType {
  casa('CASA', 'Casa'),
  apartamento('APARTAMENTO', 'Apartamento'),
  predio('PREDIO', 'Prédio'),
  condominio('CONDOMINIO', 'Condomínio'),
  outro('OUTRO', 'Outro');

  const ResidenceType(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static ResidenceType fromApi(String? value) {
    final normalized = value?.toUpperCase().trim();
    return ResidenceType.values.firstWhere(
      (type) => type.apiValue == normalized || type.name.toUpperCase() == normalized,
      orElse: () => ResidenceType.casa,
    );
  }

  bool get requiresBuilding =>
      this == ResidenceType.apartamento || this == ResidenceType.predio;

  bool get requiresApartment => this == ResidenceType.apartamento;
}

enum ClientSource {
  api('API', 'API'),
  windows('WINDOWS', 'Windows Gestão'),
  androidGestao('ANDROID_GESTAO', 'Android Gestão'),
  androidEntregador('ANDROID_ENTREGADOR', 'Android Entregador'),
  portaAPorta('PORTA_A_PORTA', 'Porta-a-porta'),
  whatsapp('WHATSAPP', 'WhatsApp'),
  importacao('IMPORTACAO', 'Importação'),
  outro('OUTRO', 'Outro');

  const ClientSource(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static ClientSource fromApi(String? value) {
    final normalized = value?.toUpperCase().trim();
    return ClientSource.values.firstWhere(
      (source) =>
          source.apiValue == normalized || source.name.toUpperCase() == normalized,
      orElse: () => ClientSource.androidGestao,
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
    required this.status,
    required this.source,
    required this.consentOperational,
    required this.createdAt,
    required this.updatedAt,
    this.building,
    this.apartment,
    this.locationReference,
    this.notes,
    this.campaignId,
    this.registeredBy,
    this.consentMarketing = false,
    this.consentVersion,
    this.inactiveAt,
    this.syncState = LocalSyncState.synced,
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
  final String? locationReference;
  final String? notes;
  final ClientStatus status;
  final ClientSource source;
  final String? campaignId;
  final String? registeredBy;
  final bool consentOperational;
  final bool consentMarketing;
  final String? consentVersion;
  final DateTime? inactiveAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final LocalSyncState syncState;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String get displayPhone => PhoneNormalizer.format(phone);

  String get addressLine {
    final parts = <String>[
      if (block.trim().isNotEmpty) block.trim(),
      if (building != null && building!.trim().isNotEmpty) building!.trim(),
      if (apartment != null && apartment!.trim().isNotEmpty)
        'Apto ${apartment!.trim()}',
      if (locationReference != null && locationReference!.trim().isNotEmpty)
        locationReference!.trim(),
    ];
    return parts.isEmpty ? 'Sem endereço registado' : parts.join(' · ');
  }

  String get createdAtLabel => Formatters.date(createdAt);

  Map<String, Object?> toDbMap() => {
        'id': id,
        'code': code,
        'name': name,
        'phone': phone,
        'phone_raw': phoneRaw,
        'block': block,
        'residence_type': residenceType.apiValue,
        'building': building,
        'apartment': apartment,
        'location_reference': locationReference,
        'notes': notes,
        'status': status.apiValue,
        'source': source.apiValue,
        'campaign_id': campaignId,
        'registered_by': registeredBy,
        'consent_operational': consentOperational ? 1 : 0,
        'consent_marketing': consentMarketing ? 1 : 0,
        'consent_version': consentVersion,
        'inactive_at': inactiveAt?.toUtc().toIso8601String(),
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'sync_state': syncState.dbValue,
      };

  factory Client.fromDbMap(Map<String, Object?> map) {
    return Client(
      id: map['id']!.toString(),
      code: (map['code'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      phone: (map['phone'] ?? '').toString(),
      phoneRaw: (map['phone_raw'] ?? map['phone'] ?? '').toString(),
      block: (map['block'] ?? '').toString(),
      residenceType: ResidenceType.fromApi(map['residence_type']?.toString()),
      building: _nullable(map['building']),
      apartment: _nullable(map['apartment']),
      locationReference: _nullable(map['location_reference']),
      notes: _nullable(map['notes']),
      status: ClientStatus.fromApi(map['status']?.toString()),
      source: ClientSource.fromApi(map['source']?.toString()),
      campaignId: _nullable(map['campaign_id']),
      registeredBy: _nullable(map['registered_by']),
      consentOperational: _asBool(map['consent_operational'], fallback: true),
      consentMarketing: _asBool(map['consent_marketing']),
      consentVersion: _nullable(map['consent_version']),
      inactiveAt: _parseDate(map['inactive_at']),
      createdAt: _parseDate(map['created_at']) ?? DateTime.now(),
      updatedAt: _parseDate(map['updated_at']) ?? DateTime.now(),
      syncState: LocalSyncState.fromDb(map['sync_state']?.toString()),
    );
  }

  factory Client.fromApiJson(Map<String, dynamic> json) {
    final phone = (json['phone'] ?? '').toString();
    final createdAt = _parseDate(json['createdAt'] ?? json['created_at']);
    return Client(
      id: (json['id'] ?? '').toString(),
      code: (json['code'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      phone: phone,
      phoneRaw: (json['phoneRaw'] ?? json['phone_raw'] ?? phone).toString(),
      block: (json['block'] ?? '').toString(),
      residenceType: ResidenceType.fromApi(json['residenceType']?.toString() ??
          json['residence_type']?.toString()),
      building: _nullable(json['building']),
      apartment: _nullable(json['apartment']),
      locationReference: _nullable(
        json['locationReference'] ?? json['location_reference'],
      ),
      notes: _nullable(json['notes']),
      status: ClientStatus.fromApi(json['status']?.toString()),
      source: ClientSource.fromApi(json['source']?.toString()),
      campaignId: _nullable(json['campaignId'] ?? json['campaign_id']),
      registeredBy: _nullable(json['registeredBy'] ?? json['registered_by']),
      consentOperational: _asBool(
        json['consentOperational'] ?? json['consent_operational'],
        fallback: true,
      ),
      consentMarketing: _asBool(
        json['consentMarketing'] ?? json['consent_marketing'],
      ),
      consentVersion:
          _nullable(json['consentVersion'] ?? json['consent_version']),
      inactiveAt: _parseDate(json['inactiveAt'] ?? json['inactive_at']),
      createdAt: createdAt ?? DateTime.now(),
      updatedAt: _parseDate(json['updatedAt'] ?? json['updated_at']) ??
          createdAt ??
          DateTime.now(),
      syncState: LocalSyncState.synced,
    );
  }

  Client copyWith({
    String? code,
    String? name,
    String? phone,
    String? phoneRaw,
    String? block,
    ResidenceType? residenceType,
    String? building,
    String? apartment,
    String? locationReference,
    String? notes,
    ClientStatus? status,
    ClientSource? source,
    bool? consentOperational,
    bool? consentMarketing,
    String? consentVersion,
    DateTime? inactiveAt,
    DateTime? updatedAt,
    LocalSyncState? syncState,
    bool clearInactiveAt = false,
  }) {
    return Client(
      id: id,
      code: code ?? this.code,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      phoneRaw: phoneRaw ?? this.phoneRaw,
      block: block ?? this.block,
      residenceType: residenceType ?? this.residenceType,
      building: building ?? this.building,
      apartment: apartment ?? this.apartment,
      locationReference: locationReference ?? this.locationReference,
      notes: notes ?? this.notes,
      status: status ?? this.status,
      source: source ?? this.source,
      campaignId: campaignId,
      registeredBy: registeredBy,
      consentOperational: consentOperational ?? this.consentOperational,
      consentMarketing: consentMarketing ?? this.consentMarketing,
      consentVersion: consentVersion ?? this.consentVersion,
      inactiveAt: clearInactiveAt ? null : (inactiveAt ?? this.inactiveAt),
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

  static bool _asBool(Object? value, {bool fallback = false}) {
    if (value == null) return fallback;
    if (value is bool) return value;
    if (value is num) return value != 0;
    final text = value.toString().toLowerCase();
    return text == 'true' || text == '1';
  }

  static DateTime? _parseDate(Object? value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString())?.toLocal();
  }
}

class PhoneCheckResult {
  const PhoneCheckResult({
    required this.normalizedPhone,
    required this.exists,
    this.clientId,
    this.clientCode,
    this.clientName,
    this.clientStatus,
    this.fromRemote = false,
  });

  final String normalizedPhone;
  final bool exists;
  final String? clientId;
  final String? clientCode;
  final String? clientName;
  final String? clientStatus;
  final bool fromRemote;

  factory PhoneCheckResult.fromJson(Map<String, dynamic> json) {
    return PhoneCheckResult(
      normalizedPhone: (json['normalizedPhone'] ?? '').toString(),
      exists: json['exists'] == true,
      clientId: json['clientId']?.toString(),
      clientCode: json['clientCode']?.toString(),
      clientName: json['clientName']?.toString(),
      clientStatus: json['clientStatus']?.toString(),
      fromRemote: true,
    );
  }
}
