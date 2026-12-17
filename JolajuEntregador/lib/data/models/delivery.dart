enum TipoMorada {
  moradiaSimplex,
  duplex,
  predio;

  String get label {
    switch (this) {
      case TipoMorada.moradiaSimplex:
        return 'Moradia Simplex';
      case TipoMorada.duplex:
        return 'Duplex';
      case TipoMorada.predio:
        return 'Prédio';
    }
  }

  /// Moradia Simplex e Duplex apresentam apenas Quadra e Casa.
  /// Prédio apresenta Quadra, Prédio e Apartamento.
  bool get usesCasaOnly =>
      this == TipoMorada.moradiaSimplex || this == TipoMorada.duplex;

  static TipoMorada fromValue(String value) {
    if (value == 'moradia') return TipoMorada.moradiaSimplex;
    if (value == 'apartamento') return TipoMorada.predio;
    return TipoMorada.values.firstWhere(
      (e) => e.name == value,
      orElse: () => TipoMorada.moradiaSimplex,
    );
  }
}

/// Prazo de uma entrega pendente: expira às 23:59 do dia agendado; nas 24 h
/// antes fica "A expirar" (alerta em destaque).
enum Prazo { emDia, aExpirar, expirada }

enum DeliveryStatus {
  pendente,
  entregue,
  naoRealizada;

  String get label {
    switch (this) {
      case DeliveryStatus.pendente:
        return 'Pendente';
      case DeliveryStatus.entregue:
        return 'Entregue';
      case DeliveryStatus.naoRealizada:
        return 'Não realizada';
    }
  }

  static DeliveryStatus fromValue(String value) {
    if (value == 'cancelada') return DeliveryStatus.naoRealizada;
    return DeliveryStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => DeliveryStatus.pendente,
    );
  }
}

class Delivery {
  const Delivery({
    required this.id,
    required this.nomeCliente,
    required this.telefone,
    required this.tipoMorada,
    required this.quadra,
    this.predio,
    this.apartamento,
    this.numeroCasa,
    required this.galaoAtual,
    required this.galaoReceber,
    this.garrafaoVazioRecolhido = false,
    this.qtdGarrafoesVaziosRecolhidos = 0,
    this.galaoesVaziosRecolhidos = const [],
    this.galaoesRegistados = const [],
    this.status = DeliveryStatus.pendente,
    this.observacoes,
    this.motivoNaoRealizacao,
    this.dataAgendada,
    this.remarcada = false,
    this.qtdGarrafoes = 1,
    this.atualizadoEm,
    this.isSynced = true,
    this.codigo = '',
    this.descricao = '',
    this.valorTotal = 0,
    this.valorRecebido,
    this.metodoPagamento,
    this.customerType,
  });

  final String id;
  final String nomeCliente;
  final String telefone;
  final TipoMorada tipoMorada;
  final String quadra;
  final String? predio;
  final String? apartamento;
  final String? numeroCasa;

  /// Número/código do garrafão que o cliente já possui.
  final String galaoAtual;

  /// Número/código do garrafão cheio que o cliente vai receber.
  final String galaoReceber;

  /// Registo de recolha de garrafões vazios na entrega.
  final bool garrafaoVazioRecolhido;
  final int qtdGarrafoesVaziosRecolhidos;
  final List<String> galaoesVaziosRecolhidos;
  final List<String> galaoesRegistados;

  final DeliveryStatus status;
  final String? observacoes;
  final String? motivoNaoRealizacao;
  final DateTime? dataAgendada;

  /// A data foi mudada (remarcada) depois de agendada.
  final bool remarcada;

  /// Quantos garrafões a encomenda leva (um código por garrafão).
  final int qtdGarrafoes;
  final DateTime? atualizadoEm;
  final bool isSynced;

  /// Código da entrega no servidor (ex.: ENT-000012).
  final String codigo;

  /// O que entregar (itens da encomenda, ex.: "2× Garrafão 20L").
  final String descricao;

  /// Valor da encomenda, para sugerir o valor a cobrar.
  final double valorTotal;

  /// Pagamento recebido na entrega (gera entrada no financeiro da gestão).
  final double? valorRecebido;

  /// DINHEIRO, MULTICAIXA ou TRANSFERENCIA.
  final String? metodoPagamento;
  final String? customerType;

  bool get isAnonymousClient =>
      customerType == 'ANONIMO' || customerType == 'INDEPENDENTE';

  /// Códigos dos garrafões entregues (vários ficam em [galaoReceber],
  /// separados por vírgula).
  List<String> get codigosEntregues => galaoReceber
      .split(',')
      .map((c) => c.trim())
      .where((c) => c.isNotEmpty)
      .toList();

  List<String> get codigosGalaoesRegistados {
    final registered = galaoesRegistados
        .map((code) => code.trim())
        .where((code) => code.isNotEmpty)
        .toSet()
        .toList();
    if (registered.isNotEmpty) return registered;
    final legacyCode = galaoAtual.trim();
    return legacyCode.isEmpty ? const [] : [legacyCode];
  }

  /// Visualização dinâmica das moradas:
  /// - Moradia Simplex / Duplex: apenas Quadra e Casa.
  /// - Prédio: Quadra, Prédio e Apartamento.
  String get enderecoFormatado {
    if (tipoMorada.usesCasaOnly) {
      return 'Quadra $quadra • Casa ${numeroCasa ?? '-'}';
    }
    return 'Quadra $quadra • Prédio ${predio ?? '-'} • Apt ${apartamento ?? '-'}';
  }

  /// Fim do prazo: 23:59:59 do dia agendado.
  DateTime? get fimDoPrazo {
    final d = dataAgendada?.toLocal();
    if (d == null) return null;
    return DateTime(d.year, d.month, d.day, 23, 59, 59);
  }

  Prazo prazoEm(DateTime now) {
    final fim = fimDoPrazo;
    if (status != DeliveryStatus.pendente || fim == null) return Prazo.emDia;
    if (now.isAfter(fim)) return Prazo.expirada;
    if (!now.isBefore(fim.subtract(const Duration(hours: 24)))) {
      return Prazo.aExpirar;
    }
    return Prazo.emDia;
  }

  Prazo get prazo => prazoEm(DateTime.now());

  Delivery copyWith({
    String? id,
    String? nomeCliente,
    String? telefone,
    TipoMorada? tipoMorada,
    String? quadra,
    String? predio,
    String? apartamento,
    String? numeroCasa,
    String? galaoAtual,
    String? galaoReceber,
    bool? garrafaoVazioRecolhido,
    int? qtdGarrafoesVaziosRecolhidos,
    List<String>? galaoesVaziosRecolhidos,
    List<String>? galaoesRegistados,
    DeliveryStatus? status,
    String? observacoes,
    String? motivoNaoRealizacao,
    DateTime? dataAgendada,
    bool? remarcada,
    int? qtdGarrafoes,
    DateTime? atualizadoEm,
    bool? isSynced,
    String? codigo,
    String? descricao,
    double? valorTotal,
    double? valorRecebido,
    String? metodoPagamento,
    String? customerType,
    bool clearObservacoes = false,
    bool clearMotivoNaoRealizacao = false,
    bool clearDataAgendada = false,
    bool clearGalaoesVaziosRecolhidos = false,
  }) {
    return Delivery(
      id: id ?? this.id,
      nomeCliente: nomeCliente ?? this.nomeCliente,
      telefone: telefone ?? this.telefone,
      tipoMorada: tipoMorada ?? this.tipoMorada,
      quadra: quadra ?? this.quadra,
      predio: predio ?? this.predio,
      apartamento: apartamento ?? this.apartamento,
      numeroCasa: numeroCasa ?? this.numeroCasa,
      galaoAtual: galaoAtual ?? this.galaoAtual,
      galaoReceber: galaoReceber ?? this.galaoReceber,
      garrafaoVazioRecolhido:
          garrafaoVazioRecolhido ?? this.garrafaoVazioRecolhido,
      qtdGarrafoesVaziosRecolhidos:
          qtdGarrafoesVaziosRecolhidos ?? this.qtdGarrafoesVaziosRecolhidos,
      galaoesVaziosRecolhidos: clearGalaoesVaziosRecolhidos
          ? const []
          : (galaoesVaziosRecolhidos ?? this.galaoesVaziosRecolhidos),
      galaoesRegistados: galaoesRegistados ?? this.galaoesRegistados,
      status: status ?? this.status,
      observacoes: clearObservacoes ? null : (observacoes ?? this.observacoes),
      motivoNaoRealizacao: clearMotivoNaoRealizacao
          ? null
          : (motivoNaoRealizacao ?? this.motivoNaoRealizacao),
      dataAgendada: clearDataAgendada
          ? null
          : (dataAgendada ?? this.dataAgendada),
      remarcada: remarcada ?? this.remarcada,
      qtdGarrafoes: qtdGarrafoes ?? this.qtdGarrafoes,
      atualizadoEm: atualizadoEm ?? this.atualizadoEm,
      isSynced: isSynced ?? this.isSynced,
      codigo: codigo ?? this.codigo,
      descricao: descricao ?? this.descricao,
      valorTotal: valorTotal ?? this.valorTotal,
      valorRecebido: valorRecebido ?? this.valorRecebido,
      metodoPagamento: metodoPagamento ?? this.metodoPagamento,
      customerType: customerType ?? this.customerType,
    );
  }

  factory Delivery.fromJson(Map<String, dynamic> json) {
    return Delivery(
      id: json['id'] as String,
      nomeCliente: json['nomeCliente'] as String,
      telefone: json['telefone'] as String,
      tipoMorada: TipoMorada.fromValue(
        (json['tipoMorada'] ?? json['tipoCasa'] ?? 'moradiaSimplex') as String,
      ),
      quadra: json['quadra'] as String,
      predio: json['predio'] as String?,
      apartamento: json['apartamento'] as String?,
      numeroCasa: json['numeroCasa'] as String?,
      galaoAtual: json['galaoAtual'] as String,
      galaoReceber: json['galaoReceber'] as String,
      garrafaoVazioRecolhido: json['garrafaoVazioRecolhido'] as bool? ?? false,
      qtdGarrafoesVaziosRecolhidos:
          json['qtdGarrafoesVaziosRecolhidos'] as int? ?? 0,
      galaoesVaziosRecolhidos:
          (json['galaoesVaziosRecolhidos'] as List<dynamic>? ?? const [])
              .cast<String>(),
      galaoesRegistados:
          (json['galaoesRegistados'] as List<dynamic>? ?? const [])
              .cast<String>(),
      status: DeliveryStatus.fromValue(json['status'] as String),
      observacoes: json['observacoes'] as String?,
      motivoNaoRealizacao:
          (json['motivoNaoRealizacao'] ?? json['motivoCancelamento'])
              as String?,
      dataAgendada: json['dataAgendada'] != null
          ? DateTime.tryParse(json['dataAgendada'] as String)
          : null,
      remarcada: json['remarcada'] as bool? ?? false,
      qtdGarrafoes: json['qtdGarrafoes'] as int? ?? 1,
      atualizadoEm: json['atualizadoEm'] != null
          ? DateTime.tryParse(json['atualizadoEm'] as String)
          : null,
      isSynced: json['isSynced'] as bool? ?? true,
      codigo: json['codigo'] as String? ?? '',
      descricao: json['descricao'] as String? ?? '',
      valorTotal: (json['valorTotal'] as num?)?.toDouble() ?? 0,
      valorRecebido: (json['valorRecebido'] as num?)?.toDouble(),
      metodoPagamento: json['metodoPagamento'] as String?,
      customerType: json['customerType'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'nomeCliente': nomeCliente,
      'telefone': telefone,
      'tipoMorada': tipoMorada.name,
      'quadra': quadra,
      'predio': predio,
      'apartamento': apartamento,
      'numeroCasa': numeroCasa,
      'galaoAtual': galaoAtual,
      'galaoReceber': galaoReceber,
      'garrafaoVazioRecolhido': garrafaoVazioRecolhido,
      'qtdGarrafoesVaziosRecolhidos': qtdGarrafoesVaziosRecolhidos,
      'galaoesVaziosRecolhidos': galaoesVaziosRecolhidos,
      'galaoesRegistados': galaoesRegistados,
      'status': status.name,
      'observacoes': observacoes,
      'motivoNaoRealizacao': motivoNaoRealizacao,
      'dataAgendada': dataAgendada?.toIso8601String(),
      'remarcada': remarcada,
      'qtdGarrafoes': qtdGarrafoes,
      'atualizadoEm': atualizadoEm?.toIso8601String(),
      'isSynced': isSynced,
      'codigo': codigo,
      'descricao': descricao,
      'valorTotal': valorTotal,
      'valorRecebido': valorRecebido,
      'metodoPagamento': metodoPagamento,
      'customerType': customerType,
    };
  }
}
