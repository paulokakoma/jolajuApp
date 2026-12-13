/// Perfis de utilizador do backend (`RoleCode`).
enum UserRole {
  admin('ADMIN', 'Administrador'),
  manager('MANAGER', 'Gestor'),
  finance('FINANCE', 'Financeiro'),
  warehouse('WAREHOUSE', 'Armazém'),
  courier('COURIER', 'Entregador'),
  operator('OPERATOR', 'Operador');

  const UserRole(this.code, this.label);
  final String code;
  final String label;

  static UserRole? fromCode(String code) {
    for (final role in values) {
      if (role.code == code) return role;
    }
    return null;
  }
}

/// Utilizador tal como a gestão o vê (lista de contas, entregadores).
class ManagedUser {
  const ManagedUser({
    required this.id,
    required this.username,
    required this.fullName,
    required this.roles,
    required this.active,
    this.email,
  });

  final String id;
  final String username;
  final String fullName;
  final String? email;
  final Set<String> roles;
  final bool active;

  bool get isCourier => roles.contains(UserRole.courier.code);
  bool get isOperator => roles.contains(UserRole.operator.code);

  String get rolesLabel =>
      roles.map((code) => UserRole.fromCode(code)?.label ?? code).join(', ');

  factory ManagedUser.fromApiJson(Map<String, dynamic> json) {
    return ManagedUser(
      id: json['id']?.toString() ?? '',
      username: json['username']?.toString() ?? '',
      fullName: json['fullName']?.toString() ?? '',
      email: json['email']?.toString(),
      roles: {
        for (final role in (json['roles'] as List? ?? const []))
          role.toString(),
      },
      active: (json['status']?.toString() ?? 'ACTIVE') == 'ACTIVE',
    );
  }
}
