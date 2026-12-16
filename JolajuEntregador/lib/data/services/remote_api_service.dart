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
