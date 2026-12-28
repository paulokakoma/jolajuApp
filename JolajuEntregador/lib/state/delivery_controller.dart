import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/models/delivery.dart';
import '../data/repositories/delivery_repository.dart';
import '../services/delivery_notifier.dart';

typedef EmptyBottleCollection = ({
  String code,
  String clientName,
  DateTime? collectedAt,
  String? reason,
});

class DeliveryController extends ChangeNotifier {
  DeliveryController({required this._repository});

  final DeliveryRepository _repository;

  String _activeDriverId = '';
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
  int get pendingCount => pendingDeliveries.length;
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

  /// Pendentes: expiradas primeiro, depois as que expiram hoje, depois as
  /// restantes por data.
  List<Delivery> get pendingDeliveries {
    final now = DateTime.now();
    int rank(Delivery d) => switch (d.prazoEm(now)) {
      Prazo.expirada => 0,
      Prazo.aExpirar => 1,
      Prazo.emDia => 2,
    };
    // Só as entregas de hoje (e as expiradas por resolver); as futuras
    // ficam escondidas até ao dia.
    final endOfToday = DateTime(now.year, now.month, now.day + 1);
    final due = _deliveries
        .where(
          (d) =>
              d.status == DeliveryStatus.pendente &&
              (d.dataAgendada == null ||
                  d.dataAgendada!.toLocal().isBefore(endOfToday)),
        )
        .toList()
      ..sort(
        (a, b) => (a.dataAgendada ?? DateTime(9999)).compareTo(
          b.dataAgendada ?? DateTime(9999),
        ),
      );
    // Uma por cliente: só a mais antiga por fazer. A seguinte aparece quando
    // esta for entregue (o plano é de 3 em 3 ou 5 em 5 dias, nunca duas
    // de uma vez).
    final seen = <String>{};
    final list = [
      for (final d in due)
        if (seen.add(d.telefone.isEmpty ? d.id : d.telefone)) d,
    ];
    list.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      if (r != 0) return r;
      final da = a.dataAgendada ?? DateTime(9999);
      final db = b.dataAgendada ?? DateTime(9999);
      return da.compareTo(db);
    });
    return list;
  }

  int get expiringCount =>
      pendingDeliveries.where((d) => d.prazo == Prazo.aExpirar).length;

  int get expiredCount =>
      pendingDeliveries.where((d) => d.prazo == Prazo.expirada).length;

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
  }

  // Com internet, cada ação vai logo para o servidor; sem internet, fica no
  // telefone até o entregador tocar na nuvem ou o timer do ecrã principal
  // voltar a sincronizar (de minuto a minuto).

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

  /// Tempo máximo de uma sincronização.
  static const Duration syncTimeout = Duration(seconds: 25);

  Future<SyncResult?> sync({required String driverId}) async {
    if (_isSyncing) return null;

    _activeDriverId = driverId;
    _isSyncing = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Nunca fica a rodar sem fim: passado o limite, desiste e avisa.
      final response = await _repository
          .syncWithServer(driverId: driverId)
          .timeout(syncTimeout);
      final before = {for (final d in pendingDeliveries) d.id};
      final firstSync = _lastSyncAt == null && _deliveries.isEmpty;
      _deliveries = response.deliveries;
      _lastSyncAt = response.result.syncedAt;
      // Entregas por fazer que não estavam na lista: avisa no telemóvel.
      if (!firstSync) {
        final fresh = [
          for (final d in pendingDeliveries)
            if (!before.contains(d.id)) d,
        ];
        unawaited(DeliveryNotifier.instance.newDeliveries(fresh));
      }
      return response.result;
    } on TimeoutException {
      _errorMessage = 'O servidor não respondeu';
      return null;
    } catch (_) {
      _errorMessage = 'Falha ao sincronizar com o sistema. Tente novamente.';
      return null;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  void clear() {
    _deliveries = [];
    _lastSyncAt = null;
    _errorMessage = null;
    notifyListeners();
  }
}
