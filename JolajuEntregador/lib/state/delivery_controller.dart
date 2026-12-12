import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/models/delivery.dart';
import '../data/repositories/delivery_repository.dart';

typedef EmptyBottleCollection = ({
  String code,
  String clientName,
  DateTime? collectedAt,
  String? reason,
});

class DeliveryController extends ChangeNotifier {
  DeliveryController({required this._repository});

  final DeliveryRepository _repository;

  String _activeDriverId = 'drv-01';
  List<Delivery> _deliveries = [];
  bool _isLoading = false;
  bool _isSyncing = false;
  DateTime? _lastSyncAt;
  String? _errorMessage;

  List<Delivery> get deliveries => List.unmodifiable(_deliveries);
  bool get isLoading => _isLoading;
  bool get isSyncing => _isSyncing;
  DateTime? get lastSyncAt => _lastSyncAt;
  String? get errorMessage => _errorMessage;

  int get totalCount => _deliveries.length;
  int get pendingCount =>
      _deliveries.where((d) => d.status == DeliveryStatus.pendente).length;
  int get deliveredCount =>
      _deliveries.where((d) => d.status == DeliveryStatus.entregue).length;
  int get notDeliveredCount =>
      _deliveries.where((d) => d.status == DeliveryStatus.naoRealizada).length;
  int get unsyncedCount => _deliveries.where((d) => !d.isSynced).length;

  int get totalEmptyBottlesCollected => _deliveries.fold<int>(
    0,
    (sum, d) =>
        sum + (d.garrafaoVazioRecolhido ? d.qtdGarrafoesVaziosRecolhidos : 0),
  );

  List<Delivery> get pendingDeliveries =>
      _deliveries.where((d) => d.status == DeliveryStatus.pendente).toList();

  List<Delivery> get historyDeliveries {
    final completed = _deliveries
        .where((d) => d.status != DeliveryStatus.pendente)
        .toList();
    completed.sort((a, b) {
      final dateA = a.atualizadoEm ?? DateTime.fromMillisecondsSinceEpoch(0);
      final dateB = b.atualizadoEm ?? DateTime.fromMillisecondsSinceEpoch(0);
      return dateB.compareTo(dateA);
    });
    return completed;
  }

  List<EmptyBottleCollection> get emptyBottleCollections {
    final collections = <EmptyBottleCollection>[];
    for (final delivery in historyDeliveries) {
      if (delivery.status != DeliveryStatus.entregue) continue;
      for (final code in delivery.galaoesVaziosRecolhidos) {
        collections.add((
          code: code,
          clientName: delivery.nomeCliente,
          collectedAt: delivery.atualizadoEm,
          reason: delivery.observacoes,
        ));
      }
    }
    return collections;
  }

  Delivery? findById(String id) {
    for (final delivery in _deliveries) {
      if (delivery.id == id) return delivery;
    }
    return null;
  }

  Future<void> loadDeliveries({required String driverId}) async {
    _activeDriverId = driverId;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _deliveries = await _repository.loadDeliveries(driverId: driverId);
      _lastSyncAt = await _repository.getLastSyncAt(driverId: driverId);
    } catch (_) {
      _errorMessage =
          'Não foi possível carregar as entregas. '
          'Verifique a ligação e sincronize.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
    _startAutoSync(driverId);
  }

  Timer? _autoSync;

  /// Sincroniza sozinho de minuto a minuto: novas entregas, remarcações e
  /// trocas feitas pela gestão chegam sem o entregador ter de puxar a lista.
  void _startAutoSync(String driverId) {
    _autoSync?.cancel();
    _autoSync = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!_isSyncing) sync(driverId: driverId);
    });
  }

  @override
  void dispose() {
    _autoSync?.cancel();
    super.dispose();
  }

  Future<void> markAsDelivered({
    required String deliveryId,
    String? galaoAtual,
    String? galaoReceber,
    required List<String> galaoesVaziosRecolhidos,
    String? observacoes,
    double? valorRecebido,
    String? metodoPagamento,
  }) async {
    _deliveries = await _repository.markAsDelivered(
      driverId: _activeDriverId,
      deliveryId: deliveryId,
      galaoAtual: galaoAtual,
      galaoReceber: galaoReceber,
      galaoesVaziosRecolhidos: galaoesVaziosRecolhidos,
      observacoes: observacoes,
      valorRecebido: valorRecebido,
      metodoPagamento: metodoPagamento,
    );
    notifyListeners();
  }

  Future<void> markAsNotDelivered({
    required String deliveryId,
    required String motivo,
  }) async {
    _deliveries = await _repository.markAsNotDelivered(
      driverId: _activeDriverId,
      deliveryId: deliveryId,
      motivo: motivo,
    );
    notifyListeners();
  }

  Future<void> rescheduleDelivery({
    required String deliveryId,
    required DateTime scheduledDate,
  }) async {
    _deliveries = await _repository.rescheduleDelivery(
      driverId: _activeDriverId,
      deliveryId: deliveryId,
      scheduledDate: scheduledDate,
    );
    notifyListeners();
  }

  Future<SyncResult?> sync({required String driverId}) async {
    if (_isSyncing) return null;

    _activeDriverId = driverId;
    _isSyncing = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _repository.syncWithServer(driverId: driverId);
      _deliveries = response.deliveries;
      _lastSyncAt = response.result.syncedAt;
      return response.result;
    } catch (_) {
      _errorMessage = 'Falha ao sincronizar com o sistema. Tente novamente.';
      return null;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  void clear() {
    _autoSync?.cancel();
    _autoSync = null;
    _deliveries = [];
    _lastSyncAt = null;
    _errorMessage = null;
    notifyListeners();
  }
}
