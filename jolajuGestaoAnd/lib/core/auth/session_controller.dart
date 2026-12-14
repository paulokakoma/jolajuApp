import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../api/api_error.dart';
import '../api/token_source.dart';
import '../config/app_config.dart';
import 'auth_service.dart';
import 'password_hasher.dart';
import 'user_profile.dart';

class SessionController extends ChangeNotifier implements TokenSource {
  SessionController({
    required AuthService authService,
    required SessionStore store,
    String? deviceId,
    PasswordHasher? passwordHasher,
  }) : _authService = authService,
       _store = store,
       _deviceId = deviceId,
       _hasher = passwordHasher ?? PasswordHasher();

  final AuthService _authService;
  final SessionStore _store;
  final PasswordHasher _hasher;
  String? _deviceId;

  /// Verificador da palavra-passe do gestor neste telefone (login offline).
  static const String _verifierKey = 'jolaju_offline_verifier_v1';

  /// Credenciais do último login certo, no armazenamento seguro: abrem a
  /// sessão no servidor sozinhas quando a app entrou sem internet.
  static const String _credentialsKey = 'jolaju_credentials_v1';

  UserProfile? _user;
  String? _accessToken;
  String? _refreshToken;
  DateTime? _expiresAt;
  bool _initialized = false;
  bool _busy = false;
  bool _isDemo = false;
  String? _errorMessage;
  Future<bool>? _refreshInFlight;

  UserProfile? get user => _user;
  bool get initialized => _initialized;
  bool get isLoggedIn => _user != null;
  bool get isBusy => _busy;
  bool get isDemo => _isDemo;
  String? get errorMessage => _errorMessage;
  String? get deviceId => _deviceId;

  @override
  String? get accessToken => _accessToken;

  Future<void> initialize() async {
    _deviceId ??= await _loadOrCreateDeviceId();
    await _ensureBootstrapVerifier();
    // A app abre sempre no login (gestor ou operador escolhem a conta);
    // a sessão anterior não é retomada.
    await _store.delete(SecureSessionStore.sessionKey);

    _initialized = true;
    notifyListeners();
  }

  Future<String> _loadOrCreateDeviceId() async {
    final existing = await _store.read(SecureSessionStore.deviceIdKey);
    if (existing != null && existing.trim().isNotEmpty) {
      return existing.trim();
    }
    final created = const Uuid().v4();
    await _store.write(SecureSessionStore.deviceIdKey, created);
    return created;
  }

  /// Entra com o servidor; sem ligação (ou servidor em baixo), valida a
  /// palavra-passe com o verificador guardado neste telefone.
  Future<void> login({
    required String username,
    required String password,
  }) async {
    _busy = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Offline-first: a base local deste telemóvel decide primeiro. Se a
      // conta e a senha estão cá, entra já; o servidor é contactado depois,
      // em segundo plano.
      if (await _loginOffline(username, password)) {
        Future.microtask(refresh);
        return;
      }
      final deviceId = _deviceId ?? await _loadOrCreateDeviceId();
      _deviceId = deviceId;
      final data = await _authService.login(
        username: username,
        password: password,
        deviceId: deviceId,
      );
      _isDemo = false;
      _accessToken = data.accessToken;
      _refreshToken = data.refreshToken;
      _expiresAt = DateTime.now().add(Duration(seconds: data.expiresIn));
      _user = data.user;
      await _persist();
      await _saveVerifier(username, password, data.user);
      await _store.write(
        _credentialsKey,
        jsonEncode({'username': username.trim(), 'password': password}),
      );
    } on ApiException catch (error) {
      final unavailable =
          error.isNetworkError || (error.statusCode ?? 0) >= 500;
      if (!unavailable || !await _loginOffline(username, password)) {
        _errorMessage = wrongCredentials;
        throw const ApiException(
          message: wrongCredentials,
          statusCode: 401,
          code: 'BAD_CREDENTIALS',
        );
      }
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// A única mensagem de erro do login.
  static const String wrongCredentials = 'Utilizador ou senha incorretos.';

  /// Um verificador por conta: o gestor e os operadores entram offline.
  static String _verifierFor(String username) =>
      '$_verifierKey:${username.trim().toLowerCase()}';

  /// Conta criada aqui pelo gestor (ex.: operador): entra neste telemóvel
  /// mesmo sem ligação.
  Future<void> rememberAccount(
    String username,
    String password,
    UserProfile user,
  ) => _saveVerifier(username, password, user);

  Future<bool> _loginOffline(String username, String password) async {
    final raw =
        await _store.read(_verifierFor(username)) ??
        await _store.read(_verifierKey);
    if (raw == null) return false;
    final saved = jsonDecode(raw) as Map<String, dynamic>;
    if ((saved['username'] as String).toLowerCase() !=
        username.trim().toLowerCase()) {
      return false;
    }
    final ok = await _hasher.verify(
      password: password,
      salt: saved['salt'] as String,
      hash: saved['hash'] as String,
      iterations: saved['iterations'] as int,
    );
    if (!ok) return false;
    _isDemo = false;
    _accessToken = null;
    _refreshToken = null;
    _expiresAt = DateTime.now();
    _user = UserProfile.fromJson(
      Map<String, dynamic>.from(saved['user'] as Map),
    );
    await _persist();
    await _store.write(
      _credentialsKey,
      jsonEncode({'username': username.trim(), 'password': password}),
    );
    return true;
  }

  Future<void> _saveVerifier(
    String username,
    String password,
    UserProfile user,
  ) async {
    final v = await _hasher.hash(password);
    await _store.write(
      _verifierFor(username),
      jsonEncode({
        'username': username.trim(),
        'user': user.toJson(),
        'salt': v.salt,
        'hash': v.hash,
        'iterations': v.iterations,
      }),
    );
  }

  /// Primeiro arranque: o gestor inicial (o mesmo da API) já entra offline.
  Future<void> _ensureBootstrapVerifier() async {
    if (await _store.read(_verifierFor(AppConfig.bootstrapUsername)) != null ||
        await _store.read(_verifierKey) != null) {
      return;
    }
    await _saveVerifier(
      AppConfig.bootstrapUsername,
      AppConfig.bootstrapPassword,
      const UserProfile(
        id: 'local-admin',
        username: AppConfig.bootstrapUsername,
        fullName: 'Administrador',
        roles: {'ADMIN'},
      ),
    );
  }

  /// Sessão local para explorar a app sem servidor. Nunca é apresentada como
  /// uma sessão real: [isDemo] fica verdadeiro e a sincronização é desativada.
  Future<void> startDemoSession() async {
    _busy = true;
    _errorMessage = null;
    notifyListeners();

    _isDemo = true;
    _accessToken = null;
    _refreshToken = null;
    _expiresAt = DateTime.now().add(const Duration(days: 365));
    _user = const UserProfile(
      id: 'demo-manager',
      username: 'gestor',
      fullName: 'Gestor Jolaju',
      email: 'gestao@jolaju.ao',
      roles: {'MANAGER'},
    );
    await _persist();
    _busy = false;
    notifyListeners();
  }

  @override
  Future<bool> refresh() {
    return _refreshInFlight ??= _doRefresh().whenComplete(() {
      _refreshInFlight = null;
    });
  }

  Future<bool> _doRefresh() async {
    final token = _refreshToken;
    if (_isDemo) return false;
    if (token == null || token.isEmpty) return _reloginWithSavedCredentials();
    try {
      final deviceId = _deviceId ?? await _loadOrCreateDeviceId();
      final data = await _authService.refresh(
        refreshToken: token,
        deviceId: deviceId,
      );
      _accessToken = data.accessToken;
      _refreshToken = data.refreshToken;
      _expiresAt = DateTime.now().add(Duration(seconds: data.expiresIn));
      _user = data.user;
      await _persist();
      notifyListeners();
      return true;
    } on ApiException {
      return false;
    } on Exception {
      return false;
    }
  }

  /// Entrou sem internet: abre a sessão no servidor com as credenciais
  /// guardadas, sem pedir nada ao gestor.
  Future<bool> _reloginWithSavedCredentials() async {
    final raw = await _store.read(_credentialsKey);
    if (raw == null || _user == null) return false;
    final saved = jsonDecode(raw) as Map<String, dynamic>;
    try {
      final deviceId = _deviceId ?? await _loadOrCreateDeviceId();
      final data = await _authService.login(
        username: saved['username'] as String,
        password: saved['password'] as String,
        deviceId: deviceId,
      );
      _accessToken = data.accessToken;
      _refreshToken = data.refreshToken;
      _expiresAt = DateTime.now().add(Duration(seconds: data.expiresIn));
      _user = data.user;
      await _persist();
      notifyListeners();
      return true;
    } on ApiException catch (error) {
      if (!error.isNetworkError && (error.statusCode ?? 0) < 500) {
        // A palavra-passe mudou no servidor: deixa de tentar sozinho.
        await _store.delete(_credentialsKey);
      }
      return false;
    }
  }

  @override
  /// O servidor recusou a sessão. Offline-first: quem entrou continua a
  /// trabalhar com a base do telemóvel; só se descarta o token (volta a
  /// tentar entrar no servidor mais tarde, em segundo plano).
  Future<void> forceLogout() async {
    _accessToken = null;
    _refreshToken = null;
    await _persist();
    notifyListeners();
  }

  Future<void> logout() async {
    final token = _refreshToken;
    final demo = _isDemo;
    await _clearLocal();
    notifyListeners();
    if (!demo && token != null && token.isNotEmpty) {
      await _authService.logout(refreshToken: token);
    }
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  void _applyStored(StoredSession stored) {
    _isDemo = stored.isDemo;
    _user = stored.user;
    _accessToken = stored.isDemo ? null : stored.accessToken;
    _refreshToken = stored.isDemo ? null : stored.refreshToken;
    _expiresAt = stored.expiresAt;
  }

  Future<void> _persist() async {
    final user = _user;
    if (user == null) return;
    final stored = StoredSession(
      accessToken: _accessToken ?? '',
      refreshToken: _refreshToken ?? '',
      expiresAt: _expiresAt ?? DateTime.now(),
      user: user,
      isDemo: _isDemo,
    );
    await _store.write(SecureSessionStore.sessionKey, stored.encode());
  }

  Future<void> _clearLocal() async {
    _user = null;
    _accessToken = null;
    _refreshToken = null;
    _expiresAt = null;
    _isDemo = false;
    _errorMessage = null;
    await _store.delete(SecureSessionStore.sessionKey);
    await _store.delete(_credentialsKey);
  }

  String get appVersion => AppConfig.appVersion;
}
