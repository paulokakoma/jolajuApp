import 'dart:async';

import 'package:flutter/foundation.dart';

import '../services/connectivity_service.dart';

class ConnectivityController extends ChangeNotifier {
  ConnectivityController({required this._service});

  final ConnectivityService _service;
  StreamSubscription<bool>? _subscription;

  bool _isOnline = true;
  bool _isChecking = false;

  bool get isOnline => _isOnline;
  bool get isChecking => _isChecking;

  Future<void> initialize() async {
    _isOnline = await _service.checkIsOnline();
    _subscription = _service.onStatusChanged.listen((online) {
      if (_isOnline != online) {
        _isOnline = online;
        notifyListeners();
      }
    });
    notifyListeners();
  }

  Future<bool> refresh() async {
    _isChecking = true;
    notifyListeners();

    try {
      final online = await _service.checkIsOnline();
      _isOnline = online;
      return online;
    } catch (_) {
      // Uma falha ao verificar a rede não pode impedir a sincronização:
      // trata-se como "sem ligação" e a app continua a trabalhar localmente.
      _isOnline = false;
      return false;
    } finally {
      _isChecking = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _service.dispose();
    super.dispose();
  }
}
