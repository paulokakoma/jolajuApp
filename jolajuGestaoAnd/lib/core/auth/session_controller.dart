import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../api/api_error.dart';
import '../api/token_source.dart';
import '../config/app_config.dart';
import 'auth_service.dart';
import 'user_profile.dart';

class SessionController extends ChangeNotifier implements TokenSource {
  SessionController({
    required AuthService authService,
    required SessionStore store,
    String? deviceId,
  })  : _authService = authService,
        _store = store,
        _deviceId = deviceId;

  final AuthService _authService;
  final SessionStore _store;
  String? _deviceId;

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
    final stored = StoredSession.decode(
      await _store.read(SecureSessionStore.sessionKey),
    );

    if (stored != null) {
      _applyStored(stored);
      final needsRefresh = !stored.isDemo &&
          (stored.accessToken.isEmpty ||
              stored.expiresAt.isBefore(
                DateTime.now().add(const Duration(seconds: 30)),
              ));
      if (needsRefresh && stored.canRefresh) {
        await refresh();
      }
    }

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

  Future<void> login({
    required String username,
    required String password,
  }) async {
    _busy = true;
    _errorMessage = null;
    notifyListeners();

    try {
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
    } on ApiException catch (error) {
      _errorMessage = error.message;
      rethrow;
    } finally {
      _busy = false;
      notifyListeners();
    }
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
    if (_isDemo || token == null || token.isEmpty) return false;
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

  @override
  Future<void> forceLogout() async {
    await _clearLocal();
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
  }

  String get appVersion => AppConfig.appVersion;
}
