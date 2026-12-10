import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

import '../../data/models/auth_session.dart';

/// Sessão guardada no Windows Credential Manager (ou no Keychain no macOS)
/// através de `flutter_secure_storage`.
class SessionStore {
  SessionStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              // O "data protection keychain" (predefinição no macOS) exige
              // entitlement de Keychain e assinatura com equipa Apple; sem
              // isso o macOS recusa a escrita com PlatformException (-34018).
              mOptions: MacOsOptions(usesDataProtectionKeychain: false),
            );

  final FlutterSecureStorage _storage;
  static const String _sessionKey = 'jolaju.session';
  static const String _deviceKey = 'jolaju.device_id';
  static const Uuid _uuid = Uuid();

  Future<AuthSession?> read() async {
    try {
      final raw = await _storage.read(key: _sessionKey);
      return AuthSession.decode(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> write(AuthSession session) async {
    await _storage.write(key: _sessionKey, value: session.encode());
  }

  Future<void> clear() async {
    await _storage.delete(key: _sessionKey);
  }

  Future<String> ensureDeviceId() async {
    try {
      final existing = await _storage.read(key: _deviceKey);
      if (existing != null && existing.isNotEmpty) return existing;
      final generated = _uuid.v4();
      await _storage.write(key: _deviceKey, value: generated);
      return generated;
    } catch (_) {
      // Último recurso: identificador efémero desta execução. O login continua
      // funcional, mas o dispositivo não é reconhecido entre arranques.
      return 'device-${_uuid.v4()}';
    }
  }
}
