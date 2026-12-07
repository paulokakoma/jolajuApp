import '../models/delivery.dart';
import '../services/local_storage_service.dart';
import '../services/remote_api_service.dart';

class SyncResult {
  const SyncResult({
    required this.pushedCount,
    required this.totalDeliveries,
    required this.newDeliveriesCount,
    required this.syncedAt,
  });

  final int pushedCount;
  final int totalDeliveries;
  final int newDeliveriesCount;
  final DateTime syncedAt;
}

class DeliveryRepository {
  DeliveryRepository({required this._localStorage, required this._remoteApi});

  final LocalStorageService _localStorage;
  final RemoteApiService _remoteApi;

  Future<List<Delivery>> loadDeliveries({required String driverId}) async {
    if (await _localStorage.hasStoredDeliveries(driverId)) {
      return _localStorage.getDeliveries(driverId);
    }

    // Primeiro carregamento: busca a carga inicial e guarda no SQLite para trabalho offline.
    final initial = await _remoteApi.fetchDeliveries(
      driverId: driverId,
      syncCycle: 0,
    );
    await _localStorage.saveDeliveries(driverId, initial);
    await _localStorage.setLastSyncAt(driverId, DateTime.now());
    return initial;
  }

  Future<DateTime?> getLastSyncAt({required String driverId}) =>
      _localStorage.getLastSyncAt(driverId);

  Future<List<Delivery>> markAsDelivered({
    required String driverId,
    required String deliveryId,
    String? galaoAtual,
    String? galaoReceber,
    required List<String> galaoesVaziosRecolhidos,
    String? observacoes,
  }) async {
    final collectedCodes = galaoesVaziosRecolhidos
        .map((code) => code.trim())
        .toList();
    if (collectedCodes.any((code) => code.isEmpty)) {
      throw ArgumentError('Informe o código de cada galão recolhido.');
    }
    if (collectedCodes.toSet().length != collectedCodes.length) {
      throw ArgumentError('Os códigos dos galões recolhidos devem ser únicos.');
    }

    final current = await _localStorage.getDeliveries(driverId);
    Delivery? updatedItem;
    final updated = current.map((item) {
      if (item.id != deliveryId) return item;
      final registeredCodes = item.codigosGalaoesRegistados.toSet();
      if (collectedCodes.any((code) => !registeredCodes.contains(code))) {
        throw ArgumentError(
          'Só é possível recolher galões registados para este cliente.',
        );
      }
      updatedItem = item.copyWith(
        status: DeliveryStatus.entregue,
        galaoAtual: galaoAtual ?? item.galaoAtual,
        galaoReceber: galaoReceber ?? item.galaoReceber,
        garrafaoVazioRecolhido: collectedCodes.isNotEmpty,
        qtdGarrafoesVaziosRecolhidos: collectedCodes.length,
        galaoesVaziosRecolhidos: collectedCodes,
        observacoes: observacoes,
        clearObservacoes: observacoes == null,
        atualizadoEm: DateTime.now(),
        isSynced: false,
        clearMotivoNaoRealizacao: true,
      );
      return updatedItem!;
    }).toList();

    if (updatedItem != null) {
      await _localStorage.updateDelivery(driverId, updatedItem!);
    }
    return updated;
  }

  Future<List<Delivery>> markAsNotDelivered({
    required String driverId,
    required String deliveryId,
    required String motivo,
  }) async {
    final trimmedMotivo = motivo.trim();
    if (trimmedMotivo.isEmpty) {
      throw ArgumentError('O motivo da não realização é obrigatório.');
    }

    final current = await _localStorage.getDeliveries(driverId);
    Delivery? updatedItem;
    final updated = current.map((item) {
      if (item.id != deliveryId) return item;
      updatedItem = item.copyWith(
        status: DeliveryStatus.naoRealizada,
        motivoNaoRealizacao: trimmedMotivo,
        garrafaoVazioRecolhido: false,
        qtdGarrafoesVaziosRecolhidos: 0,
        galaoesVaziosRecolhidos: const [],
        atualizadoEm: DateTime.now(),
        isSynced: false,
      );
      return updatedItem!;
    }).toList();

    if (updatedItem != null) {
      await _localStorage.updateDelivery(driverId, updatedItem!);
    }
    return updated;
  }

  Future<List<Delivery>> rescheduleDelivery({
    required String driverId,
    required String deliveryId,
    required DateTime scheduledDate,
  }) async {
    final selectedDay = DateTime(
      scheduledDate.year,
      scheduledDate.month,
      scheduledDate.day,
    );
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (selectedDay.isBefore(today)) {
      throw ArgumentError.value(
        scheduledDate,
        'scheduledDate',
        'A nova data não pode estar no passado.',
      );
    }

    final current = await _localStorage.getDeliveries(driverId);
    Delivery? updatedItem;
    final updated = current.map((item) {
      if (item.id != deliveryId) return item;
      if (item.status != DeliveryStatus.pendente) {
        throw StateError('Só é possível remarcar entregas por efetuar.');
      }
      updatedItem = item.copyWith(
        status: DeliveryStatus.pendente,
        dataAgendada: selectedDay,
        atualizadoEm: DateTime.now(),
        isSynced: false,
      );
      return updatedItem!;
    }).toList();

    if (updatedItem == null) {
      throw StateError('Entrega não encontrada para reagendamento.');
    }

    await _localStorage.updateDelivery(driverId, updatedItem!);
    return updated;
  }

  Future<({List<Delivery> deliveries, SyncResult result})> syncWithServer({
    required String driverId,
  }) async {
    final localList = await _localStorage.getDeliveries(driverId);
    final pendingUpdates = localList.where((d) => !d.isSynced).toList();

    if (pendingUpdates.isNotEmpty) {
      await _remoteApi.pushDeliveryUpdates(pendingUpdates);
    }

    final nextCycle = await _localStorage.getSyncCycle(driverId) + 1;
    final remoteList = await _remoteApi.fetchDeliveries(
      driverId: driverId,
      syncCycle: nextCycle,
    );

    final localById = {for (final item in localList) item.id: item};
    var newCount = 0;
    final merged = <Delivery>[];

    for (final remoteItem in remoteList) {
      final existing = localById[remoteItem.id];
      if (existing != null) {
        final keepLocalState =
            !existing.isSynced || existing.status != DeliveryStatus.pendente;
        merged.add(
          (keepLocalState ? existing : remoteItem).copyWith(isSynced: true),
        );
      } else {
        newCount++;
        merged.add(remoteItem.copyWith(isSynced: true));
      }
    }

    final remoteIds = remoteList.map((e) => e.id).toSet();
    for (final localItem in localList) {
      if (!remoteIds.contains(localItem.id)) {
        merged.add(localItem.copyWith(isSynced: true));
      }
    }

    final now = DateTime.now();
    await _localStorage.saveDeliveries(driverId, merged);
    await _localStorage.setSyncCycle(driverId, nextCycle);
    await _localStorage.setLastSyncAt(driverId, now);

    return (
      deliveries: merged,
      result: SyncResult(
        pushedCount: pendingUpdates.length,
        totalDeliveries: merged.length,
        newDeliveriesCount: newCount,
        syncedAt: now,
      ),
    );
  }
}
