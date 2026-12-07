import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

class BiometricAuthResult {
  const BiometricAuthResult({
    required this.authenticated,
    this.errorMessage,
  });

  final bool authenticated;
  final String? errorMessage;
}

abstract class BiometricService {
  Future<bool> isAvailable();
  Future<BiometricAuthResult> authenticate({required String reason});
}

class DeviceBiometricService implements BiometricService {
  DeviceBiometricService({LocalAuthentication? localAuth})
      : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;

  @override
  Future<bool> isAvailable() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      if (!supported && !canCheck) return false;
      final enrolled = await _localAuth.getAvailableBiometrics();
      return enrolled.isNotEmpty || supported;
    } on PlatformException {
      return false;
    } on LocalAuthException {
      return false;
    }
  }

  @override
  Future<BiometricAuthResult> authenticate({required String reason}) async {
    try {
      final available = await isAvailable();
      if (!available) {
        return const BiometricAuthResult(
          authenticated: false,
          errorMessage:
              'Biometria não configurada ou indisponível neste dispositivo.',
        );
      }

      final success = await _localAuth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        sensitiveTransaction: true,
        persistAcrossBackgrounding: true,
      );

      return BiometricAuthResult(
        authenticated: success,
        errorMessage: success ? null : 'Autenticação biométrica cancelada.',
      );
    } on LocalAuthException catch (e) {
      return BiometricAuthResult(
        authenticated: false,
        errorMessage: _mapLocalAuthError(e),
      );
    } on PlatformException catch (e) {
      return BiometricAuthResult(
        authenticated: false,
        errorMessage: e.message ?? 'Erro ao verificar biometria.',
      );
    }
  }

  String _mapLocalAuthError(LocalAuthException exception) {
    switch (exception.code) {
      case LocalAuthExceptionCode.noBiometricsEnrolled:
      case LocalAuthExceptionCode.noCredentialsSet:
        return 'Nenhuma biometria cadastrada no aparelho.';
      case LocalAuthExceptionCode.noBiometricHardware:
        return 'Este dispositivo não possui sensor biométrico.';
      case LocalAuthExceptionCode.temporaryLockout:
      case LocalAuthExceptionCode.biometricLockout:
        return 'Biometria bloqueada temporariamente. Use nome e senha.';
      case LocalAuthExceptionCode.userCanceled:
      case LocalAuthExceptionCode.systemCanceled:
        return 'Autenticação biométrica cancelada.';
      default:
        return 'Não foi possível validar a biometria.';
    }
  }
}
