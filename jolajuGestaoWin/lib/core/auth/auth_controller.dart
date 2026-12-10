import 'package:flutter/foundation.dart';

import '../../data/models/auth_session.dart';
import '../../data/outbox/outbox_service.dart';
import '../../data/repositories/user_repository.dart';
import '../api/api_client.dart';
import '../api/api_error.dart';
import 'session_store.dart';

/// Estado de autenticação da aplicação.
class AuthController extends ChangeNotifier {
  AuthController({
    required this.api,
    required this.store,
    required this.outboxActor,
    required this.userRepository,
  });

  final ApiClient api;
  final SessionStore store;
  final OutboxActor outboxActor;
  final UserRepository userRepository;

  AuthSession? _session;
  bool _initialized = false;
  bool _busy = false;
  String? _error;
  String? _notice;

  AuthSession? get session => _session;
  bool get initialized => _initialized;
  bool get busy => _busy;
  String? get error => _error;
  String? get notice => _notice;
  bool get isAuthenticated => _session != null;
  UserSummary? get user => _session?.user;
  String get deviceId => api.deviceId;

  String get displayName {
    final name = user?.fullName.trim() ?? '';
    if (name.isNotEmpty) return name;
    return user?.username ?? 'Utilizador';
  }

  String get roleLabel {
    final roles = user?.roles ?? const <String>{};
    if (roles.contains('ADMIN')) return 'Administrador';
    if (roles.contains('MANAGER')) return 'Gestor';
    if (roles.contains('FINANCE')) return 'Financeiro';
    if (roles.contains('WAREHOUSE')) return 'Armazém';
    if (roles.contains('COURIER')) return 'Entregador';
    return 'Utilizador';
  }

  Future<void> initialize() async {
    try {
      api.deviceId = await store.ensureDeviceId();
      api.onSessionRefreshed = _persistRefreshedSession;
      final stored = await store.read();
      if (stored != null) {
        await userRepository.cacheAuthenticatedUser(stored.user);
        _session = stored;
        if (stored.offline) {
          api.clearSession();
        } else {
          api.setSession(stored);
        }
        _syncActor(stored);
      }
    } finally {
      _initialized = true;
      notifyListeners();
    }
  }

  Future<bool> login({
    required String username,
    required String password,
  }) async {
    if (_busy) return false;
    _busy = true;
    _error = null;
    _notice = null;
    notifyListeners();
    try {
      final session = await api.login(
        username: username.trim(),
        password: password,
      );
      await userRepository.cacheAuthenticatedUser(
        session.user,
        password: password,
      );
      await store.write(session);
      _session = session;
      _syncActor(session);
      return true;
    } on ApiException catch (exception) {
      if (exception.isNetworkError) {
        final offlineUser = await userRepository.authenticateOffline(
          username: username,
          password: password,
        );
        if (offlineUser != null) {
          final offlineSession = AuthSession(
            accessToken: '',
            refreshToken: '',
            user: offlineUser,
            obtainedAt: DateTime.now().toUtc(),
            offline: true,
          );
          await store.write(offlineSession);
          api.setSession(offlineSession);
          _session = offlineSession;
          _notice =
              'Sessão offline iniciada. Os dados ficam neste dispositivo; '
              'termine a sessão e volte a entrar com internet para sincronizar.';
          _syncActor(offlineSession);
          return true;
        }
        _error =
            'Não foi possível autenticar offline. Verifique os dados ou '
            'ligue-se à internet para iniciar sessão.';
        return false;
      }
      _error = exception.message;
      return false;
    } catch (exception) {
      api.clearSession();
      _error = 'Não foi possível iniciar sessão: $exception';
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    _busy = true;
    notifyListeners();
    try {
      await api.logout();
    } finally {
      // O verificador offline (PBKDF2) mantém-se: permite voltar a entrar
      // sem internet. É substituído no próximo login online bem-sucedido.
      await store.clear();
      _session = null;
      _error = null;
      _notice = null;
      outboxActor.update(
        actorId: 'local',
        actorRole: 'LOCAL',
        deviceId: api.deviceId,
      );
      _busy = false;
      notifyListeners();
    }
  }

  /// Usado quando a API responde 401 e a renovação falha.
  Future<void> forceLogout(String message) async {
    await store.clear();
    api.clearSession();
    _session = null;
    _error = message;
    notifyListeners();
  }

  Future<void> clearMessages() async {
    _error = null;
    _notice = null;
    notifyListeners();
  }

  void showNotice(String message) {
    _notice = message;
    notifyListeners();
  }

  Future<void> _persistRefreshedSession(AuthSession refreshed) async {
    final current = _session;
    if (current == null) return;
    final merged = current.copyWith(
      accessToken: refreshed.accessToken,
      refreshToken: refreshed.refreshToken,
      expiresInSeconds: refreshed.expiresInSeconds,
      user: refreshed.user,
      obtainedAt: refreshed.obtainedAt,
    );
    await userRepository.cacheAuthenticatedUser(merged.user);
    _session = merged;
    await store.write(merged);
    _syncActor(merged);
    notifyListeners();
  }

  void _syncActor(AuthSession session) {
    final roles = session.user.roles.toList();
    outboxActor.update(
      actorId: session.user.id,
      actorRole: roles.isEmpty ? 'LOCAL' : roles.first,
      deviceId: api.deviceId,
    );
  }
}
