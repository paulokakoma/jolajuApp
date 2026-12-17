import 'dart:convert';

/// Utilizador autenticado, tal como devolvido em `TokenResponse.user`.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.username,
    required this.fullName,
    this.email,
    this.roles = const <String>{},
  });

  final String id;
  final String username;
  final String fullName;
  final String? email;
  final Set<String> roles;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final rawRoles = json['roles'];
    return UserProfile(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      fullName:
          (json['fullName'] ?? json['full_name'] ?? json['username'] ?? '')
              .toString(),
      email: json['email']?.toString(),
      roles: rawRoles is Iterable
          ? rawRoles.map((role) => role.toString()).toSet()
          : const <String>{},
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'username': username,
    'fullName': fullName,
    'email': email,
    'roles': roles.toList(),
  };

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) {
      return username.isEmpty ? '?' : username[0].toUpperCase();
    }
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  /// Operador: usa só o ecrã próprio (não a gestão completa).
  bool get isOperator => primaryRole == 'OPERATOR';

  /// O entregador usa só a app Jolaju Entregador, nunca a gestão.
  bool get canUseGestao => primaryRole != 'COURIER';

  String get primaryRole {
    if (roles.contains('ADMIN')) return 'ADMIN';
    if (roles.contains('MANAGER')) return 'MANAGER';
    if (roles.contains('FINANCE')) return 'FINANCE';
    if (roles.contains('WAREHOUSE')) return 'WAREHOUSE';
    if (roles.contains('COURIER')) return 'COURIER';
    if (roles.contains('OPERATOR')) return 'OPERATOR';
    return roles.isEmpty ? 'MANAGER' : roles.first;
  }

  String get roleLabel => switch (primaryRole) {
    'ADMIN' => 'Administrador',
    'MANAGER' => 'Gestor',
    'FINANCE' => 'Financeiro',
    'WAREHOUSE' => 'Armazém',
    'COURIER' => 'Entregador',
    'OPERATOR' => 'Operador',
    _ => primaryRole,
  };
}

/// Resposta de `POST /auth/login` e `POST /auth/refresh`.
class AuthSessionData {
  const AuthSessionData({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresIn;
  final UserProfile user;

  factory AuthSessionData.fromJson(Map<String, dynamic> json) {
    final userJson = json['user'];
    if (userJson is! Map) {
      throw const FormatException('Resposta de autenticação sem utilizador.');
    }
    final accessToken = json['accessToken']?.toString() ?? '';
    final refreshToken = json['refreshToken']?.toString() ?? '';
    if (accessToken.isEmpty || refreshToken.isEmpty) {
      throw const FormatException('Resposta de autenticação sem tokens.');
    }
    final rawExpires = json['expiresIn'];
    return AuthSessionData(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresIn: rawExpires is num
          ? rawExpires.toInt()
          : int.tryParse(rawExpires?.toString() ?? '') ?? 3600,
      user: UserProfile.fromJson(Map<String, dynamic>.from(userJson)),
    );
  }

  Map<String, dynamic> toJson() => {
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresIn': expiresIn,
    'user': user.toJson(),
  };
}

/// Sessão persistida no armazenamento seguro.
class StoredSession {
  const StoredSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final UserProfile user;

  bool get canRefresh => refreshToken.isNotEmpty;

  String encode() => jsonEncode({
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt.toUtc().toIso8601String(),
    'user': user.toJson(),
  });

  static StoredSession? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      final userJson = json['user'];
      if (userJson is! Map) return null;
      return StoredSession(
        accessToken: json['accessToken']?.toString() ?? '',
        refreshToken: json['refreshToken']?.toString() ?? '',
        expiresAt:
            DateTime.tryParse(json['expiresAt']?.toString() ?? '')?.toLocal() ??
            DateTime.fromMillisecondsSinceEpoch(0),
        user: UserProfile.fromJson(Map<String, dynamic>.from(userJson)),
      );
    } on FormatException {
      return null;
    }
  }
}
