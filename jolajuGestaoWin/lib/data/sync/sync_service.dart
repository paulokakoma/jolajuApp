import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_error.dart';
import '../../data/outbox/outbox_service.dart';
import '../repositories/bottle_repository.dart';
import '../repositories/user_repository.dart';
import '../local/app_database.dart';
import 'remote_change_applier.dart';

class SyncOutcome {
  const SyncOutcome({
    this.pushed = 0,
    this.accepted = 0,
    this.duplicate = 0,
    this.rejected = 0,
    this.conflict = 0,
    this.pulled = 0,
    this.message = '',
    this.unavailable = false,
    this.needsLogin = false,
  });

  final int pushed;
  final int accepted;
  final int duplicate;
  final int rejected;
  final int conflict;
  final int pulled;
  final String message;
  final bool unavailable;

  /// Sem sessão iniciada: é preciso entrar para sincronizar com o servidor.
  final bool needsLogin;
}

/// Serviço de sincronização incremental com a API.
///
/// Protocolo definido em `docs/especificacao/00-arquitetura-transversal.md`:
/// `POST /api/v1/sync/push` e `GET /api/v1/sync/pull?cursor=`.
class SyncService {
  SyncService({
    required this.api,
    required this.outbox,
    required this.changes,
    required this.users,
    required this.bottles,
  });

  final ApiClient api;
  final OutboxService outbox;
  final RemoteChangeApplier changes;
  final UserRepository users;
  final BottleRepository bottles;

  /// Limite de páginas por sincronização, para não bloquear indefinidamente.
  static const int _maxPullPages = 50;

  static const String _cursorKey = 'sync.cursor';
  static const String lastSyncKey = 'sync.last_at';

  Future<SyncOutcome> sync() async {
    if (!api.hasSession) {
      return const SyncOutcome(
        message:
            'A aguardar o servidor. Os registos ficam guardados neste '
            'computador e são enviados quando houver ligação.',
        unavailable: true,
        needsLogin: true,
      );
    }
    var pushed = 0;
    var accepted = 0;
    var duplicate = 0;
    var rejected = 0;
    var conflict = 0;
    var pulled = 0;
    var unavailable = false;
    final notes = <String>[];

    // Um envio interrompido não pode ficar preso para sempre: volta à fila.
    await outbox.requeueStaleSent();
    // Envia lote a lote até a fila esvaziar (antes só ia um lote de 50 por
    // sincronização e o resto ficava pendente até ao clique seguinte).
    final tried = <String>{};
    for (var round = 0; round < 100 && !unavailable; round++) {
      final pending = [
        for (final e in await outbox.pending())
          if (tried.add(e.eventId)) e,
      ];
      if (pending.isEmpty) break;
      var failed = false;
      {
        await outbox.markSent(pending);
        try {
          final response = await api.syncPush(
            pending.map((entry) => entry.payload).toList(),
          );
          pushed += pending.length;
          final byId = {
            for (final result in response.results) result.eventId: result,
          };
          for (final entry in pending) {
            final result = byId[entry.eventId];
            if (result == null) {
              await outbox.recordFailure(
                entry,
                'O servidor não devolveu resultado para este evento.',
              );
              continue;
            }
            switch (result.result.toUpperCase()) {
              case 'ACCEPTED':
                accepted++;
                await outbox.applyResult(entry, 'ACCEPTED');
                break;
              case 'DUPLICATE':
                duplicate++;
                await outbox.applyResult(entry, 'DUPLICATE');
                break;
              case 'REJECTED':
                rejected++;
                await outbox.applyResult(
                  entry,
                  'REJECTED',
                  message: result.message ?? 'Evento rejeitado pelo servidor.',
                );
                break;
              case 'CONFLICT':
                conflict++;
                await outbox.applyResult(
                  entry,
                  'CONFLICT',
                  message: result.message ?? 'Conflito detetado no servidor.',
                );
                break;
              default:
                await outbox.recordFailure(
                  entry,
                  'Resultado desconhecido: ${result.result}',
                );
            }
          }
        } on ApiException catch (exception) {
          failed = true;
          for (final entry in pending) {
            await outbox.recordFailure(entry, exception.message);
          }
          if (exception.status == 404) {
            unavailable = true;
            notes.add(
              'O endpoint de sincronização ainda não existe no backend. '
              'As operações permanecem guardadas localmente.',
            );
          } else {
            notes.add(exception.message);
          }
        } catch (exception) {
          // Qualquer falha inesperada repõe o lote: nunca se perde uma alteração
          // local por causa de uma exceção de rede/serialização.
          failed = true;
          for (final entry in pending) {
            await outbox.recordFailure(entry, 'Falha ao enviar: $exception');
          }
          notes.add('Não foi possível enviar as alterações: $exception');
        }
      }
      if (failed) break;
    }

    if (!unavailable) {
      try {
        var cursor = await outbox.getState(_cursorKey);
        for (var page = 0; page < _maxPullPages; page++) {
          final response = await api.syncPull(cursor: cursor);
          for (final change in response.changes) {
            if (await changes.apply(change)) pulled++;
          }
          final next = response.cursor;
          if (next != null && next.isNotEmpty) {
            await outbox.setState(_cursorKey, next);
          }
          if (!response.hasMore || next == null || next == cursor) break;
          cursor = next;
        }
        await _refreshReferenceData(notes);
        // Trabalho de clientes apagados (chegado de outro aparelho) sai.
        await AppDatabase.purgeWorkOfDeletedClients(changes.database.db);
        await outbox.setState(
          lastSyncKey,
          DateTime.now().toUtc().toIso8601String(),
        );
      } on ApiException catch (exception) {
        if (exception.status == 404) {
          unavailable = true;
          notes.add(
            'O pull de sincronização ainda não está disponível no backend.',
          );
        } else {
          notes.add(exception.message);
        }
      }
    }

    final message = unavailable
        ? notes.join(' ')
        : [
            if (pushed > 0)
              '$pushed evento(s) enviado(s): $accepted aceite(s)'
                  '${duplicate > 0 ? ', $duplicate duplicado(s)' : ''}'
                  '${rejected > 0 ? ', $rejected rejeitado(s)' : ''}'
                  '${conflict > 0 ? ', $conflict conflito(s)' : ''}.',
            if (pulled > 0) '$pulled alteração(ões) recebida(s).',
            if (pushed == 0 && pulled == 0) 'Tudo sincronizado.',
            ...notes,
          ].join(' ');

    return SyncOutcome(
      pushed: pushed,
      accepted: accepted,
      duplicate: duplicate,
      rejected: rejected,
      conflict: conflict,
      pulled: pulled,
      message: message,
      unavailable: unavailable,
    );
  }
}

extension on SyncService {
  /// Dados de referência lidos por REST: utilizadores (nomes dos entregadores)
  /// e saldos de garrafões (projeção calculada no servidor).
  Future<void> _refreshReferenceData(List<String> notes) async {
    try {
      await users.upsertManaged(await api.listUsers());
    } on ApiException catch (exception) {
      // Perfis sem acesso à lista (ex.: entregador) continuam a sincronizar.
      if (exception.status != 403) notes.add(exception.message);
    }
    try {
      // Alertas de contas a pagar frescos a cada sincronização.
      await api.evaluateAlerts();
    } on ApiException catch (exception) {
      if (exception.status != 403) notes.add(exception.message);
    }
    try {
      await bottles.replaceBalancesFromServer(await api.bottleBalances());
    } on ApiException catch (exception) {
      if (exception.status != 403) notes.add(exception.message);
    }
  }
}

/// Estado observável da sincronização para a UI.
class SyncController extends ChangeNotifier {
  SyncController({required this.service});

  final SyncService service;

  int pendingCount = 0;
  int attentionCount = 0;
  bool syncing = false;
  bool? serverReachable;
  String? lastMessage;
  String? lastError;
  DateTime? lastSyncedAt;

  /// A última tentativa falhou por não haver sessão iniciada.
  bool needsLogin = false;
  Timer? _timer;
  Timer? _autoSync;

  /// Intervalo da sincronização automática enquanto há sessão: é o que faz
  /// as ações dos entregadores aparecerem na gestão sem intervenção.
  static const Duration autoSyncInterval = Duration(minutes: 1);

  void start() {
    refreshCounts();
    _timer ??= Timer.periodic(
      const Duration(seconds: 45),
      (_) => refreshCounts(),
    );
    // É este timer que faz as ações dos entregadores aparecerem na gestão
    // sem ninguém carregar no botão. O botão continua a servir para forçar.
    _autoSync ??= Timer.periodic(autoSyncInterval, (_) {
      if (syncing || isPaused() || !service.api.hasSession) return;
      unawaited(syncNow());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _autoSync?.cancel();
    super.dispose();
  }

  Future<void> refreshCounts() async {
    final pending = await service.outbox.pendingCount();
    final attention = await service.outbox.attentionCount();
    if (pending != pendingCount || attention != attentionCount) {
      pendingCount = pending;
      attentionCount = attention;
      notifyListeners();
    }
  }

  /// Verdadeiro quando a sessão não usa os dados da gestão (ex.: operador).
  bool Function() isPaused = _never;

  /// Corre depois de uma sincronização com o servidor (em segundo plano).
  Future<void> Function()? afterSync;
  static bool _never() => false;

  Future<SyncOutcome?> syncNow() async {
    if (syncing || isPaused()) return null;
    syncing = true;
    lastError = null;
    lastMessage = null;
    notifyListeners();
    try {
      final outcome = await service.sync();
      lastMessage = outcome.message;
      needsLogin = outcome.needsLogin;
      if (outcome.needsLogin) {
        lastError = outcome.message;
        return outcome;
      }
      lastSyncedAt = DateTime.now().toUtc();
      serverReachable = !outcome.unavailable;
      if (!outcome.unavailable) await afterSync?.call();
      if (outcome.unavailable) {
        lastError = outcome.message;
      }
      return outcome;
    } on ApiException catch (exception) {
      lastError = exception.message;
      if (exception.isNetworkError) serverReachable = false;
      return null;
    } catch (exception) {
      lastError = 'Falha de sincronização: $exception';
      return null;
    } finally {
      syncing = false;
      await refreshCounts();
      notifyListeners();
    }
  }

  Future<bool> testConnection() async {
    try {
      final reachable = await service.api.health();
      serverReachable = reachable;
      notifyListeners();
      return reachable;
    } catch (_) {
      serverReachable = false;
      notifyListeners();
      return false;
    }
  }
}
