class Driver {
  const Driver({
    required this.id,
    required this.nome,
    required this.username,
    required this.telefone,
    required this.zona,
  });

  final String id;
  final String nome;
  final String username;
  final String telefone;
  final String zona;

  factory Driver.fromJson(Map<String, dynamic> json) {
    return Driver(
      id: json['id'] as String,
      nome: json['nome'] as String,
      username: json['username'] as String,
      telefone: json['telefone'] as String,
      zona: json['zona'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'nome': nome,
      'username': username,
      'telefone': telefone,
      'zona': zona,
    };
  }
}
