import '../models/delivery.dart';
import '../models/driver.dart';

class AuthException implements Exception {
  AuthException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// O servidor não respondeu (sem rede): o login pode ser feito offline.
class OfflineAuthException extends AuthException {
  OfflineAuthException(super.message);
}

/// Contrato de API remota para futura integração com o backend
/// compartilhado com o sistema de gestão da Jolaju.
abstract class RemoteApiService {
  Future<Driver> login({required String nome, required String senha});

  Future<List<Delivery>> fetchDeliveries({
    required String driverId,
    required int syncCycle,
  });

  /// Envia as alterações locais. Devolve os ids que o servidor aceitou
  /// (ou que já não precisam de ser enviados).
  Future<Set<String>> pushDeliveryUpdates(List<Delivery> updates);

  /// Termina a sessão no servidor e apaga as credenciais guardadas.
  Future<void> logout();

  /// Entregador a quem pertencem os tokens guardados (ou `null`).
  Future<String?> sessionOwner();

  /// Apaga os tokens guardados neste telefone, sem falar com o servidor.
  Future<void> clearSession();
}

/// Implementação simulada (mock) enquanto o backend compartilhado não está conectado.
class MockRemoteApiService implements RemoteApiService {
  MockRemoteApiService({
    this.simulatedDelay = const Duration(milliseconds: 550),
  });

  final Duration simulatedDelay;

  static final Map<String, ({String senha, Driver driver})> _mockDrivers = {
    'carlos': (
      senha: '1234',
      driver: const Driver(
        id: 'drv-01',
        nome: 'Carlos Mateus',
        username: 'carlos',
        telefone: '+244 923 410 220',
        zona: 'Centralidade • Quadras 1–15',
      ),
    ),
    'ana': (
      senha: '1234',
      driver: const Driver(
        id: 'drv-02',
        nome: 'Ana Paula',
        username: 'ana',
        telefone: '+244 924 118 900',
        zona: 'Centralidade • Quadras 16–30',
      ),
    ),
    'jolaju': (
      senha: '1234',
      driver: const Driver(
        id: 'drv-03',
        nome: 'Entregador Jolaju',
        username: 'jolaju',
        telefone: '+244 923 000 100',
        zona: 'Rota Geral Jolaju',
      ),
    ),
  };

  @override
  Future<Driver> login({required String nome, required String senha}) async {
    await Future.delayed(simulatedDelay);

    final normalized = nome.trim().toLowerCase();
    final entry = _mockDrivers[normalized];

    if (entry == null || entry.senha != senha.trim()) {
      throw AuthException('Nome de utilizador ou senha incorretos.');
    }
    return entry.driver;
  }

  @override
  Future<List<Delivery>> fetchDeliveries({
    required String driverId,
    required int syncCycle,
  }) async {
    await Future.delayed(simulatedDelay);

    final baseList = <Delivery>[
      const Delivery(
        id: 'ent-101',
        nomeCliente: 'Mariana Sebastião',
        telefone: '+244 923 512 840',
        tipoMorada: TipoMorada.predio,
        quadra: '7',
        predio: '14',
        apartamento: '302',
        galaoAtual: 'GL-1042',
        galaoReceber: 'GL-2085',
        status: DeliveryStatus.pendente,
        observacoes:
            'Tocar o interfone 302. Cliente prefere entrega pela manhã.',
      ),
      const Delivery(
        id: 'ent-102',
        nomeCliente: 'Domingos Kiala',
        telefone: '+244 912 330 198',
        tipoMorada: TipoMorada.moradiaSimplex,
        quadra: '3',
        numeroCasa: '27',
        galaoAtual: 'GL-0891',
        galaoReceber: 'GL-2110',
        status: DeliveryStatus.pendente,
        observacoes: 'Portão azul ao lado da padaria.',
      ),
      const Delivery(
        id: 'ent-103',
        nomeCliente: 'Helena Tavares',
        telefone: '+244 934 771 004',
        tipoMorada: TipoMorada.duplex,
        quadra: '12',
        numeroCasa: '15',
        galaoAtual: 'GL-1520',
        galaoReceber: 'GL-2144',
        galaoesRegistados: ['GL-1520', 'GL-1521'],
        status: DeliveryStatus.pendente,
        observacoes: 'Duplex de esquina, deixar garrafão vazio na varanda.',
      ),
      const Delivery(
        id: 'ent-104',
        nomeCliente: 'Paulo Nzinga',
        telefone: '+244 922 609 412',
        tipoMorada: TipoMorada.predio,
        quadra: '18',
        predio: '08',
        apartamento: '104',
        galaoAtual: 'GL-0744',
        galaoReceber: 'GL-2190',
        status: DeliveryStatus.pendente,
        observacoes: 'Confirmar troca do garrafão vazio na entrada.',
      ),
      Delivery(
        id: 'ent-105',
        nomeCliente: 'Beatriz António',
        telefone: '+244 923 899 301',
        tipoMorada: TipoMorada.predio,
        quadra: '3',
        predio: '03',
        apartamento: '501',
        galaoAtual: 'GL-0610',
        galaoReceber: 'GL-1988',
        garrafaoVazioRecolhido: true,
        qtdGarrafoesVaziosRecolhidos: 1,
        galaoesVaziosRecolhidos: ['GL-0610'],
        status: DeliveryStatus.entregue,
        atualizadoEm: DateTime.now().subtract(const Duration(hours: 2)),
        isSynced: true,
      ),
      Delivery(
        id: 'ent-108',
        nomeCliente: 'Mateus Jacinto',
        telefone: '+244 921 402 910',
        tipoMorada: TipoMorada.duplex,
        quadra: '7',
        numeroCasa: '04',
        galaoAtual: 'GL-0912',
        galaoReceber: 'GL-2001',
        status: DeliveryStatus.naoRealizada,
        motivoNaoRealizacao: 'Cliente ausente no momento da entrega',
        atualizadoEm: DateTime.now().subtract(const Duration(hours: 3)),
        isSynced: true,
      ),
    ];

    if (syncCycle >= 1) {
      baseList.insert(
        0,
        const Delivery(
          id: 'ent-106',
          nomeCliente: 'Fernando Lopes',
          telefone: '+244 927 440 519',
          tipoMorada: TipoMorada.moradiaSimplex,
          quadra: '7',
          numeroCasa: '09',
          galaoAtual: 'GL-1109',
          galaoReceber: 'GL-2250',
          status: DeliveryStatus.pendente,
          observacoes: 'Novo pedido sincronizado do sistema de gestão.',
        ),
      );
    }

    if (syncCycle >= 2) {
      baseList.insert(
        0,
        const Delivery(
          id: 'ent-107',
          nomeCliente: 'Cláudia Mendes',
          telefone: '+244 929 102 778',
          tipoMorada: TipoMorada.predio,
          quadra: '18',
          predio: '21',
          apartamento: '201',
          galaoAtual: 'GL-1305',
          galaoReceber: 'GL-2299',
          status: DeliveryStatus.pendente,
          observacoes: 'Pedido urgente sincronizado do sistema de gestão.',
        ),
      );
    }

    return baseList;
  }

  @override
  Future<void> logout() async {}

  @override
  Future<String?> sessionOwner() async => null;

  @override
  Future<void> clearSession() async {}

  @override
  Future<Set<String>> pushDeliveryUpdates(List<Delivery> updates) async {
    await Future.delayed(simulatedDelay);
    return {for (final update in updates) update.id};
  }
}
