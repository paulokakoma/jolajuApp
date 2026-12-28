import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../core/api/api_error.dart';
import '../../core/auth/session_controller.dart';
import '../local/app_database.dart';
import '../models/outbox_entry.dart';
import '../outbox/outbox_repository.dart';
import '../remote/gestao_api.dart';

/// Sincronização offline-first da gestão:
/// - cada ação é gravada na outbox (e no telemóvel) e enviada para
///   `/sync/push`; sem rede, fica em fila para a próxima sincronização;
/// - depois recebe de `/sync/pull` as alterações do servidor e guarda-as
///   na base local, de onde os ecrãs leem.
/// Corre ao arrancar e de minuto a minuto. O servidor aplica cada evento uma
/// só vez (idempotência por `event_id`). O timer é o que traz para o ecrã as
/// ações feitas pelo entregador sem exigir que alguém carregue no botão.
class OutboxSync extends ChangeNotifier {
  OutboxSync({
    required this.database,
    required this.session,
    required this.api,
  });

  final AppDatabase database;
  final SessionController session;
  final GestaoApi api;
  final Uuid _uuid = const Uuid();

  int pending = 0;
  int problems = 0;
  bool syncing = false;
  DateTime? lastSyncAt;
  String? lastError;
  Timer? _timer;
  StreamSubscription<List<ConnectivityResult>>? _connectivity;

  /// Muda sempre que o servidor aceita alterações: os ecrãs recarregam.
  int revision = 0;

  static const autoSyncInterval = Duration(minutes: 1);

  /// Sincroniza de minuto a minuto logo que haja sessão. Além disso, na
  /// primeira vez num aparelho novo, recebe os dados ao entrar (senão a app
  /// abria vazia). O botão manual continua disponível para forçar.
  void start() {
    refreshCounts();
    session.addListener(_firstSyncOnLogin);
    _timer ??= Timer.periodic(autoSyncInterval, (_) => unawaited(sync()));
    // Voltou a internet: envia a fila já, sem esperar pelo minuto seguinte.
    // O trabalho local nunca depende disto — o timer continua como fallback.
    try {
      _connectivity ??= Connectivity().onConnectivityChanged.listen((result) {
        if (result.any((r) => r != ConnectivityResult.none)) {
          unawaited(sync());
        }
      });
    } catch (_) {
      // Sem canal de conectividade (tests/desktop), segue só o timer.
    }
  }

  bool _firstSyncTried = false;

  Future<void> _firstSyncOnLogin() async {
    if (_firstSyncTried || !session.isLoggedIn) return;
    _firstSyncTried = true;
    if (await api.local.meta(_cursorKey) == null) await sync();
  }

  static const _cursorKey = 'sync.cursor';

  /// Recebe as alterações do servidor e guarda-as no telemóvel. Devolve
  /// quantas foram aplicadas.
  Future<int> _pull() async {
    var applied = 0;
    var cursor = await api.local.meta(_cursorKey);
    for (var page = 0; page < 50; page++) {
      final response = await api.pull(cursor);
      final changes = [
        for (final c in (response['changes'] as List? ?? const []))
          if (c is Map) Map<String, dynamic>.from(c),
      ];
      await api.local.transaction((txn) async {
        for (final c in changes) {
          final type = c['entity_type']?.toString() ?? '';
          final id = c['entity_id']?.toString() ?? '';
          final data = c['data'];
          // Apagado na gestão (aqui ou noutro aparelho): sai do telemóvel.
          if (c['operation']?.toString() == 'DELETED' && id.isNotEmpty) {
            await api.local.remove(type, id, txn: txn);
            applied++;
            continue;
          }
          if (!GestaoApi.syncedTypes.contains(type) ||
              id.isEmpty ||
              data is! Map) {
            continue;
          }
          await api.local.put(
            type,
            id,
            Map<String, dynamic>.from(data),
            txn: txn,
          );
          applied++;
        }
      });
      final next = response['cursor']?.toString();
      if (next != null && next.isNotEmpty)
        await api.local.setMeta(_cursorKey, next);
      if (response['has_more'] != true || next == null || next == cursor) break;
      cursor = next;
    }
    return applied;
  }

  @override
  void dispose() {
    session.removeListener(_firstSyncOnLogin);
    _timer?.cancel();
    unawaited(_connectivity?.cancel());
    super.dispose();
  }

  Future<OutboxRepository> get _repo async =>
      OutboxRepository(await database.database);

  Future<void> refreshCounts() async {
    final repo = await _repo;
    pending = await repo.pendingCount();
    problems = await repo.problemCount();
    notifyListeners();
  }

  /// Grava o evento na fila local e devolve logo (`null`). O envio ao
  /// servidor corre em segundo plano; recusas aparecem em Sincronização.
  Future<String?> submit({
    required String eventType,
    required String aggregateType,
    required String aggregateId,
    required Map<String, Object?> payload,
  }) async {
    final db = await database.database;
    final eventId = _uuid.v4();
    final now = DateTime.now().toUtc();
    final user = session.user;
    final envelope = <String, Object?>{
      'event_id': eventId,
      'event_type': eventType,
      'schema_version': 1,
      'occurred_at': now.toIso8601String(),
      'actor_id': user?.id,
      'actor_role': user?.primaryRole,
      'device_id': session.deviceId,
      'app_version': session.appVersion,
      'aggregate_type': aggregateType,
      'aggregate_id': aggregateId,
      'correlation_id': _uuid.v4(),
      'idempotency_key': eventId,
      'payload': payload,
    };
    await db.insert('outbox', {
      'event_id': eventId,
      'event_type': eventType,
      'aggregate_type': aggregateType,
      'aggregate_id': aggregateId,
      'payload': jsonEncode(envelope),
      'status': OutboxStatus.pending.dbValue,
      'attempts': 0,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    });
    // Offline-first: fica gravado aqui; o servidor recebe quando houver
    // ligação. A revisão local avisa todas as abas imediatamente, sem
    // depender da sincronização com o servidor.
    await refreshCounts();
    revision++;
    notifyListeners();
    return null;
  }

  /// Envia a fila pendente. Seguro de chamar várias vezes.
  Future<void> sync() async {
    if (syncing || !session.isLoggedIn) return;
    // Sem sessão no servidor (entrou offline): tenta abri-la; se não der,
    // fica para a próxima, sem tocar no trabalho local.
    if ((session.accessToken ?? '').isEmpty && !await session.refresh()) {
      lastError = 'Sem ligação à internet';
      notifyListeners();
      return;
    }
    syncing = true;
    lastError = null;
    notifyListeners();
    try {
      final repo = await _repo;
      // A fila inteira, em lotes de 50 (antes ia só o primeiro lote e o
      // resto ficava à espera do minuto seguinte). Cada evento vai uma vez
      // por sincronização.
      final tried = <String>{};
      for (var round = 0; round < 100; round++) {
        final entries = [
          for (final e in await repo.pending())
            if (tried.add(e.eventId)) e,
        ];
        if (entries.isEmpty) break;
        await repo.markSent(entries);
        try {
          final results = await api.push(session.deviceId ?? 'android-gestao', [
            for (final e in entries) Map<String, Object?>.from(e.envelope),
          ]);
          await repo.applyResults(
            results.map(OutboxPushResult.fromJson).toList(),
            sentEntries: entries,
          );
          revision++;
        } on ApiException catch (error) {
          await repo.markAllFailed(error.message);
          lastError = error.isNetworkError
              ? 'Sem ligação à internet'
              : error.message;
          break;
        }
      }
      // Recebe o que mudou no servidor (inclui o que outros fizeram).
      try {
        final pulled = await _pull();
        await api.refreshSnapshots();
        if (pulled > 0) revision++;
        lastSyncAt = DateTime.now();
      } on ApiException catch (error) {
        lastError ??= error.isNetworkError
            ? 'Sem ligação à internet'
            : error.message;
      }
      await refreshCounts();
    } on DatabaseException catch (error) {
      lastError = 'Erro na base local: $error';
    } finally {
      syncing = false;
      notifyListeners();
    }
  }
}
