import 'package:flutter/foundation.dart';

import '../data/models/driver.dart';
import '../data/services/local_storage_service.dart';
import '../data/services/password_hasher.dart';
import '../data/services/remote_api_service.dart';
import '../services/biometric_service.dart';

class AuthController extends ChangeNotifier {
  AuthController({
    required this._localStorage,
    required this._remoteApi,
    required this._biometricService,
    PasswordHasher? passwordHasher,
  }) : _hasher = passwordHasher ?? PasswordHasher();

  final LocalStorageService _localStorage;
  final RemoteApiService _remoteApi;
  final BiometricService _biometricService;
  final PasswordHasher _hasher;

  /// Credenciais de quem entrou sem internet, só em memória: servem para
  /// abrir a sessão no servidor quando houver ligação (para sincronizar).
  ({String nome, String senha})? _offlineCredentials;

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
      _biometricEnabled &&
      _biometricDriver != null &&
      _biometricHardwareAvailable;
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
      // Guarda o verificador deste entregador para poder entrar offline.
      final credential = await _hasher.hash(senha);
      await _localStorage.saveOfflineCredential(
        username: nome,
        driver: driver,
        salt: credential.salt,
        hash: credential.hash,
        iterations: credential.iterations,
      );
      _offlineCredentials = null;
      await _startSession(driver, ativarBiometria: ativarBiometria);
      return true;
    } on OfflineAuthException {
      return _loginOffline(nome, senha, ativarBiometria: ativarBiometria);
    } on AuthException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (_) {
      _errorMessage = 'Erro ao iniciar sessão. Tente novamente.';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Sem internet: valida a senha com o verificador guardado no último
  /// login com internet DESTE entregador neste telefone.
  Future<bool> _loginOffline(
    String nome,
    String senha, {
    required bool ativarBiometria,
  }) async {
    final saved = await _localStorage.getOfflineCredential(nome);
    if (saved == null) {
      _errorMessage =
          'Sem internet. O primeiro login neste telefone precisa de internet.';
      return false;
    }
    final ok = await _hasher.verify(
      password: senha,
      salt: saved.salt,
      hash: saved.hash,
      iterations: saved.iterations,
    );
    if (!ok) {
      _errorMessage = 'Nome de utilizador ou senha incorretos.';
      return false;
    }
    _offlineCredentials = (nome: nome, senha: senha);
    await _startSession(saved.driver, ativarBiometria: ativarBiometria);
    return true;
  }

  /// Abre a sessão local de [driver]. Os tokens de outro entregador que
  /// tenham ficado no telefone são apagados: cada um só usa a sua sessão.
  Future<void> _startSession(
    Driver driver, {
    required bool ativarBiometria,
  }) async {
    final owner = await _remoteApi.sessionOwner();
    if (owner != null && owner != driver.id) {
      await _remoteApi.clearSession();
    }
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
  }

  /// Antes de sincronizar: se o entregador entrou sem internet, abre agora
  /// a sessão no servidor com as credenciais em memória. Devolve `false` se
  /// não for possível (sem rede ou senha mudada no servidor).
  Future<bool> ensureServerSession() async {
    final driver = _currentDriver;
    final credentials = _offlineCredentials;
    if (driver == null) return false;
    if (credentials == null) {
      return await _remoteApi.sessionOwner() == driver.id;
    }
    try {
      final online = await _remoteApi.login(
        nome: credentials.nome,
        senha: credentials.senha,
      );
      if (online.id != driver.id) {
        await _remoteApi.clearSession();
        return false;
      }
      _offlineCredentials = null;
      return true;
    } on OfflineAuthException {
      return false;
    } on AuthException {
      // A senha pode ter mudado no servidor, mas as credenciais locais não
      // são apagadas: o entregador continua a registar entregas offline e a
      // tentar na próxima sincronização. Só um login explícito as substitui.
      return false;
    }
  }

  Future<bool> loginWithBiometrics() async {
    if (!_biometricHardwareAvailable) {
      _errorMessage =
          'Este telefone não tem biometria configurada. Entre com a senha.';
      notifyListeners();
      return false;
    }
    if (_biometricDriver == null) {
      _errorMessage = 'Faça login com nome e senha ao menos uma vez para ativar a biometria.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final result = await _biometricService.authenticate(
      reason:
          'Confirme sua identidade para entrar como ${_biometricDriver!.nome}',
    );

    if (result.authenticated) {
      final owner = await _remoteApi.sessionOwner();
      if (owner != null && owner != _biometricDriver!.id) {
        await _remoteApi.clearSession();
      }
      _currentDriver = _biometricDriver;
      await _localStorage.saveActiveDriver(_currentDriver);
      _isLoading = false;
      notifyListeners();
      return true;
    }

    _errorMessage =
        result.errorMessage ?? 'Autenticação biométrica não concluída.';
    _isLoading = false;
    notifyListeners();
    return false;
  }

  Future<void> toggleBiometricForCurrentDriver(bool enabled) async {
    if (enabled) {
      final available = await _biometricService.isAvailable();
      _biometricHardwareAvailable = available;
      if (!available) {
        _errorMessage =
            'Biometria não disponível ou não cadastrada neste aparelho.';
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
    _offlineCredentials = null;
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
