import 'package:flutter/foundation.dart';

import '../data/models/driver.dart';
import '../data/services/local_storage_service.dart';
import '../data/services/remote_api_service.dart';
import '../services/biometric_service.dart';

class AuthController extends ChangeNotifier {
  AuthController({
    required this._localStorage,
    required this._remoteApi,
    required this._biometricService,
  });

  final LocalStorageService _localStorage;
  final RemoteApiService _remoteApi;
  final BiometricService _biometricService;

  Driver? _currentDriver;
  Driver? _biometricDriver;
  bool _biometricEnabled = false;
  bool _biometricHardwareAvailable = false;
  bool _isLoading = false;
  String? _errorMessage;
  bool _initialized = false;

  Driver? get currentDriver => _currentDriver;
  Driver? get biometricDriver => _biometricDriver;
  bool get isLoggedIn => _currentDriver != null;
  bool get biometricEnabled => _biometricEnabled;
  bool get biometricHardwareAvailable => _biometricHardwareAvailable;
  bool get canUseBiometricLogin =>
      _biometricEnabled && _biometricDriver != null && _biometricHardwareAvailable;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get initialized => _initialized;

  Future<void> initialize() async {
    _currentDriver = await _localStorage.getActiveDriver();
    _biometricDriver = await _localStorage.getBiometricDriver();
    _biometricEnabled = await _localStorage.isBiometricEnabled();
    _biometricHardwareAvailable = await _biometricService.isAvailable();
    _initialized = true;
    notifyListeners();
  }

  Future<bool> login({
    required String nome,
    required String senha,
    required bool ativarBiometria,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final driver = await _remoteApi.login(nome: nome, senha: senha);
      _currentDriver = driver;
      await _localStorage.saveActiveDriver(driver);

      if (ativarBiometria && _biometricHardwareAvailable) {
        _biometricEnabled = true;
        _biometricDriver = driver;
        await _localStorage.setBiometricEnabled(true);
        await _localStorage.saveBiometricDriver(driver);
      } else if (!ativarBiometria) {
        _biometricEnabled = false;
        await _localStorage.setBiometricEnabled(false);
      }

      _isLoading = false;
      notifyListeners();
      return true;
    } on AuthException catch (e) {
      _errorMessage = e.message;
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (_) {
      _errorMessage = 'Erro ao iniciar sessão. Tente novamente.';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> loginWithBiometrics() async {
    if (_biometricDriver == null) {
      _errorMessage =
          'Faça login com nome e senha ao menos uma vez para ativar a biometria.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final result = await _biometricService.authenticate(
      reason: 'Confirme sua identidade para entrar como ${_biometricDriver!.nome}',
    );

    if (result.authenticated) {
      _currentDriver = _biometricDriver;
      await _localStorage.saveActiveDriver(_currentDriver);
      _isLoading = false;
      notifyListeners();
      return true;
    }

    _errorMessage = result.errorMessage ?? 'Autenticação biométrica não concluída.';
    _isLoading = false;
    notifyListeners();
    return false;
  }

  Future<void> toggleBiometricForCurrentDriver(bool enabled) async {
    if (enabled) {
      final available = await _biometricService.isAvailable();
      _biometricHardwareAvailable = available;
      if (!available) {
        _errorMessage = 'Biometria não disponível ou não cadastrada neste aparelho.';
        notifyListeners();
        return;
      }

      final result = await _biometricService.authenticate(
        reason: 'Confirme sua biometria para ativar o acesso rápido na Jolaju.',
      );
      if (!result.authenticated) {
        _errorMessage = result.errorMessage;
        notifyListeners();
        return;
      }

      _biometricEnabled = true;
      _biometricDriver = _currentDriver;
      await _localStorage.setBiometricEnabled(true);
      await _localStorage.saveBiometricDriver(_currentDriver);
    } else {
      _biometricEnabled = false;
      await _localStorage.setBiometricEnabled(false);
    }

    _errorMessage = null;
    notifyListeners();
  }

  Future<void> logout() async {
    await _remoteApi.logout();
    _currentDriver = null;
    _errorMessage = null;
    await _localStorage.saveActiveDriver(null);
    notifyListeners();
  }

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }
}
