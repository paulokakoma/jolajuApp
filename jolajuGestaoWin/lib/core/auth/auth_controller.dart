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

  /// Credenciais do último login certo, para voltar a entrar no servidor
  /// sozinho. Carregadas do cofre do sistema no arranque.
  ({String username, String password})? _credentials;

  /// A única mensagem de erro do login.
  static const String wrongCredentials =
      'Utilizador ou palavra-passe incorretos.';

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
    if (roles.contains('OPERATOR')) return 'Operador';
    return 'Utilizador';
  }

  Future<void> initialize() async {
    try {
      api.deviceId = await store.ensureDeviceId();
      _credentials = await store.readCredentials();
      api.onSessionRefreshed = _persistRefreshedSession;
      // A app abre sempre no login (gestor ou operador escolhem a conta);
      // a sessão anterior não é retomada.
      await store.clear();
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
      // Offline-first: a base local deste computador decide primeiro. Se a
      // conta e a palavra-passe estão cá, entra já; o servidor (Fly.io) é
      // contactado depois, em segundo plano.
      final local = await userRepository.authenticateOffline(
        username: username,
        password: password,
      );
      if (local != null) {
        await _startLocalSession(local, username, password);
        Future.microtask(tryGoOnline);
        return true;
      }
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
      await _remember(username, password);
      _syncActor(session);
      return true;
    } on ApiException catch (exception) {
      // Sem rede ou servidor indisponível: entra com a base local.
      // Conta criada aqui e ainda na fila: o servidor ainda não a conhece.
      if (_serverUnavailable(exception) ||
          await userRepository.hasPendingAccountChange(username)) {
        return _loginOffline(username: username, password: password);
      }
      _error = wrongCredentials;
      return false;
    } catch (_) {
      // Qualquer outra falha a falar com o servidor: tenta a base local.
      api.clearSession();
      return _loginOffline(username: username, password: password);
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Configuração inicial deste computador:
  /// - `null`: já há contas aqui, entra-se como sempre;
  /// - `true`: o servidor ainda não tem gestor configurado (onboarding);
  /// - `false`: o servidor já está configurado, o primeiro acesso é online.
  /// Lança [ApiException] se não houver ligação.
  Future<bool?> needsOnboarding() async {
    if (await userRepository.hasAnyOfflineAccount()) return null;
    return !await api.setupConfigured();
  }

  /// Onboarding: define o gestor no servidor e entra logo com ele. Devolve
  /// uma mensagem de erro, ou `null`.
  Future<String?> completeSetup({
    required String fullName,
    required String username,
    required String password,
  }) async {
    try {
      await api.setup(
        fullName: fullName.trim(),
        username: username.trim(),
        password: password,
      );
    } on ApiException catch (e) {
      if (_serverUnavailable(e)) {
        return 'Sem ligação ao servidor. Verifique a internet.';
      }
      return e.message;
    }
    final ok = await login(username: username.trim(), password: password);
    return ok ? null : (_error ?? 'Não foi possível entrar.');
  }

  /// Sem rede, tempo esgotado ou o servidor a responder com erro (5xx, ou
  /// 404/502 de um proxy à frente da API).
  static bool _serverUnavailable(ApiException e) =>
      e.isNetworkError || e.status >= 500 || e.status == 404;

  Future<bool> _loginOffline({
    required String username,
    required String password,
  }) async {
    final offlineUser = await userRepository.authenticateOffline(
      username: username,
      password: password,
    );
    if (offlineUser == null) {
      _error = wrongCredentials;
      return false;
    }
    await _startLocalSession(offlineUser, username, password);
    return true;
  }

  /// Sessão com a base local (sem token do servidor).
  Future<void> _startLocalSession(
    UserSummary offlineUser,
    String username,
    String password,
  ) async {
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
    await _remember(username, password);
    _notice = null;
    _syncActor(offlineSession);
  }

  /// Garante sessão no servidor sem pedir nada à pessoa: se a sessão é
  /// offline (ou o servidor deixou de aceitar o token), volta a entrar com
  /// as credenciais do último login certo. Devolve `true` com sessão online.
  Future<bool> tryGoOnline() async {
    final current = _session;
    if (current == null) return false;
    if (!current.offline && api.hasSession) return true;
    final credentials = _credentials;
    if (credentials == null || _busy) return false;
    try {
      final session = await api.login(
        username: credentials.username,
        password: credentials.password,
      );
      // A palavra-passe é a guardada: o verificador local já corresponde,
      // por isso não se recalcula (é a parte lenta).
      await userRepository.cacheAuthenticatedUser(session.user);
      await store.write(session);
      _session = session;
      _notice = null;
      _syncActor(session);
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      if (!_serverUnavailable(e) &&
          !await userRepository.hasPendingAccountChange(credentials.username)) {
        // O servidor já não aceita esta senha (mudou noutro aparelho, ou a
        // conta foi desativada): a senha antiga deixa de entrar aqui.
        _credentials = null;
        await store.clearCredentials();
        await userRepository.clearOfflineCredentials(current.user.id);
        await forceLogout(
          'A palavra-passe desta conta mudou. Entre com a palavra-passe nova.',
        );
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Muda o nome do gestor no servidor e na base local. Devolve uma
  /// mensagem de erro, ou `null` se correu bem.
  Future<String?> changeName(String fullName) async {
    final current = _session;
    final name = fullName.trim();
    if (current == null || name.isEmpty) return 'Indique o nome.';
    if (!await tryGoOnline()) return _needsServer;
    try {
      await api.updateMe(fullName: name);
    } on ApiException catch (e) {
      return _serverUnavailable(e) ? _needsServer : e.message;
    }
    final user = UserSummary(
      id: current.user.id,
      username: current.user.username,
      fullName: name,
      email: current.user.email,
      roles: current.user.roles,
    );
    await userRepository.cacheAuthenticatedUser(user);
    _session = (_session ?? current).copyWith(user: user);
    await store.write(_session!);
    notifyListeners();
    return null;
  }

  /// Muda a palavra-passe no servidor e, a seguir, na base local (para o
  /// login sem servidor aceitar a nova). Devolve uma mensagem de erro, ou
  /// `null` se correu bem.
  Future<String?> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final current = _session;
    if (current == null) return 'Sem sessão iniciada.';
    if (!await tryGoOnline()) return _needsServer;
    try {
      await api.changeMyPassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
    } on ApiException catch (e) {
      if (_serverUnavailable(e)) return _needsServer;
      return e.code == 'WRONG_PASSWORD'
          ? 'A palavra-passe atual está incorreta.'
          : e.message;
    }
    final user = _session?.user ?? current.user;
    await userRepository.cacheAuthenticatedUser(user, password: newPassword);
    await _remember(user.username, newPassword);
    return null;
  }

  static const String _needsServer =
      'Esta alteração é feita no servidor e fica disponível quando houver ligação.';

  Future<void> _remember(String username, String password) async {
    _credentials = (username: username.trim(), password: password);
    await store.writeCredentials(username.trim(), password);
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
      await store.clearCredentials();
      _session = null;
      _credentials = null;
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
