import 'dart:convert';

class UserSummary {
  const UserSummary({
    required this.id,
    required this.username,
    required this.fullName,
    required this.roles,
    this.email,
  });

  final String id;
  final String username;
  final String fullName;
  final String? email;
  final Set<String> roles;

  bool hasRole(String role) => roles.contains(role);

  bool get isManager => hasRole('ADMIN') || hasRole('MANAGER');

  /// Operador: usa só o ecrã próprio (não a gestão completa).
  bool get isOperator => hasRole('OPERATOR') && !isManager;

  factory UserSummary.fromJson(Map<String, dynamic> json) {
    final rawRoles = json['roles'];
    final roles = <String>{};
    if (rawRoles is List) {
      roles.addAll(rawRoles.map((role) => role.toString()));
    } else if (rawRoles is String) {
      roles.addAll(rawRoles.split(',').map((role) => role.trim()));
    }
    return UserSummary(
      id: json['id']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      fullName:
          json['fullName']?.toString() ?? json['username']?.toString() ?? '',
      email: json['email']?.toString(),
      roles: roles,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'fullName': fullName,
    'email': email,
    'roles': roles.toList(),
  };
}

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
    required this.obtainedAt,
    this.expiresInSeconds = 900,
    this.tokenType = 'Bearer',
    this.offline = false,
  });

  final String accessToken;
  final String refreshToken;
  final String tokenType;
  final int expiresInSeconds;
  final UserSummary user;
  final DateTime obtainedAt;
  final bool offline;

  bool get isExpired {
    if (offline) return false;
    if (expiresInSeconds <= 0) return true;
    final expiry = obtainedAt.add(Duration(seconds: expiresInSeconds));
    return DateTime.now().toUtc().isAfter(
      expiry.subtract(const Duration(seconds: 30)),
    );
  }

  AuthSession copyWith({
    String? accessToken,
    String? refreshToken,
    int? expiresInSeconds,
    UserSummary? user,
    DateTime? obtainedAt,
    bool? offline,
  }) {
    return AuthSession(
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      tokenType: tokenType,
      expiresInSeconds: expiresInSeconds ?? this.expiresInSeconds,
      user: user ?? this.user,
      obtainedAt: obtainedAt ?? this.obtainedAt,
      offline: offline ?? this.offline,
    );
  }

  factory AuthSession.fromTokenJson(Map<String, dynamic> json) {
    return AuthSession(
      accessToken: json['accessToken']?.toString() ?? '',
      refreshToken: json['refreshToken']?.toString() ?? '',
      tokenType: json['tokenType']?.toString() ?? 'Bearer',
      expiresInSeconds: (json['expiresIn'] as num?)?.toInt() ?? 900,
      user: UserSummary.fromJson(
        Map<String, dynamic>.from(json['user'] as Map? ?? const {}),
      ),
      obtainedAt: DateTime.now().toUtc(),
    );
  }

  factory AuthSession.fromStoredJson(Map<String, dynamic> json) {
    return AuthSession(
      accessToken: json['accessToken']?.toString() ?? '',
      refreshToken: json['refreshToken']?.toString() ?? '',
      tokenType: json['tokenType']?.toString() ?? 'Bearer',
      expiresInSeconds: (json['expiresIn'] as num?)?.toInt() ?? 900,
      user: UserSummary.fromJson(
        Map<String, dynamic>.from(json['user'] as Map? ?? const {}),
      ),
      obtainedAt:
          DateTime.tryParse(json['obtainedAt']?.toString() ?? '') ??
          DateTime.now().toUtc(),
      offline: json['offline'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'tokenType': tokenType,
    'expiresIn': expiresInSeconds,
    'obtainedAt': obtainedAt.toIso8601String(),
    'offline': offline,
    'user': user.toJson(),
  };

  String encode() => jsonEncode(toJson());

  static AuthSession? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is Map) {
        return AuthSession.fromStoredJson(Map<String, dynamic>.from(json));
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}
