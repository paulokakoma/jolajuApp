import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../data/models/auth_session.dart';
import '../config/app_config.dart';

/// Sessão e identificador do dispositivo.
///
/// Por omissão ficam no Windows Credential Manager (ou no Keychain no macOS)
/// através de `flutter_secure_storage`. Com `JOLAJU_SECURE_STORAGE=false`
/// ficam num ficheiro JSON na pasta de suporte da app (desenvolvimento).
class SessionStore {
  SessionStore({FlutterSecureStorage? storage, bool? secure})
    : _backend = (secure ?? AppConfig.useSecureStorage) || storage != null
          ? _SecureBackend(
              storage ??
                  const FlutterSecureStorage(
                    // O "data protection keychain" (predefinição no macOS)
                    // exige entitlement de Keychain e assinatura com equipa
                    // Apple; sem isso o macOS recusa a escrita (-34018).
                    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
                  ),
            )
          : _FileBackend();

  final _Backend _backend;
  static const String _sessionKey = 'jolaju.session';
  static const String _deviceKey = 'jolaju.device_id';
  static const String _credentialsKey = 'jolaju.credentials';
  static const String _accountPasswordsKey = 'jolaju.account_passwords';
  static const Uuid _uuid = Uuid();

  /// Palavras-passe das contas de entregador e operador (id → senha), para
  /// o gestor as ver neste computador.
  Future<String?> accountPassword(String userId) async {
    try {
      final raw = await _backend.read(_accountPasswordsKey);
      if (raw == null) return null;
      final value = (jsonDecode(raw) as Map)[userId];
      return value is String && value.isNotEmpty ? value : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> keepAccountPassword(String userId, String password) async {
    try {
      final raw = await _backend.read(_accountPasswordsKey);
      final all = raw == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(raw) as Map);
      all[userId] = password;
      await _backend.write(_accountPasswordsKey, jsonEncode(all));
    } catch (_) {
      // Sem armazenamento: o servidor continua a ter a cópia.
    }
  }

  Future<AuthSession?> read() async {
    try {
      final raw = await _backend.read(_sessionKey);
      return AuthSession.decode(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> write(AuthSession session) async {
    await _backend.write(_sessionKey, session.encode());
  }

  Future<void> clear() async {
    await _backend.delete(_sessionKey);
  }

  /// Credenciais do último login certo, para voltar a entrar no servidor
  /// sozinho (sincronização sem pedir login). Ficam no cofre do sistema.
  Future<({String username, String password})?> readCredentials() async {
    try {
      final raw = await _backend.read(_credentialsKey);
      if (raw == null || raw.isEmpty) return null;
      final map = jsonDecode(raw);
      if (map is! Map) return null;
      final username = map['username'];
      final password = map['password'];
      if (username is! String || password is! String) return null;
      return (username: username, password: password);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeCredentials(String username, String password) async {
    try {
      await _backend.write(
        _credentialsKey,
        jsonEncode({'username': username, 'password': password}),
      );
    } catch (_) {
      // Sem cofre disponível: a reentrada automática fica só em memória.
    }
  }

  Future<void> clearCredentials() async {
    try {
      await _backend.delete(_credentialsKey);
    } catch (_) {}
  }

  Future<String> ensureDeviceId() async {
    try {
      final existing = await _backend.read(_deviceKey);
      if (existing != null && existing.isNotEmpty) return existing;
      final generated = _uuid.v4();
      await _backend.write(_deviceKey, generated);
      return generated;
    } catch (_) {
      // Último recurso: identificador efémero desta execução. O login continua
      // funcional, mas o dispositivo não é reconhecido entre arranques.
      return 'device-${_uuid.v4()}';
    }
  }
}

abstract class _Backend {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class _SecureBackend implements _Backend {
  _SecureBackend(this._storage);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Ficheiro `session.json` na pasta de suporte da app. Não é cifrado: serve
/// só para desenvolvimento, quando o cofre do sistema está desligado.
class _FileBackend implements _Backend {
  File? _file;

  Future<File> _resolve() async {
    final cached = _file;
    if (cached != null) return cached;
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return _file = File(p.join(dir.path, 'session.json'));
  }

  Future<Map<String, String>> _load() async {
    final file = await _resolve();
    if (!await file.exists()) return {};
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return {};
      return decoded.map((k, v) => MapEntry('$k', '$v'));
    } on FormatException {
      return {};
    }
  }

  Future<void> _save(Map<String, String> data) async {
    final file = await _resolve();
    await file.writeAsString(jsonEncode(data), flush: true);
  }

  @override
  Future<String?> read(String key) async => (await _load())[key];

  @override
  Future<void> write(String key, String value) async {
    final data = await _load();
    data[key] = value;
    await _save(data);
  }

  @override
  Future<void> delete(String key) async {
    final data = await _load();
    if (data.remove(key) != null) await _save(data);
  }
}
