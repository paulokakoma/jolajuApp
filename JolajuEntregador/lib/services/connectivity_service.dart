import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

abstract class ConnectivityService {
  Stream<bool> get onStatusChanged;
  Future<bool> checkIsOnline();
  void dispose();
}

class DeviceConnectivityService implements ConnectivityService {
  DeviceConnectivityService({
    Connectivity? connectivity,
    Future<bool> Function()? internetProbe,
  }) : _connectivity = connectivity ?? Connectivity(),
       _internetProbe = internetProbe ?? _defaultInternetProbe;

  final Connectivity _connectivity;
  final Future<bool> Function() _internetProbe;
  final StreamController<bool> _statusController =
      StreamController<bool>.broadcast();

  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _listening = false;

  @override
  Stream<bool> get onStatusChanged {
    if (!_listening) {
      _listening = true;
      _subscription = _connectivity.onConnectivityChanged.listen((
        results,
      ) async {
        final online = await _evaluateResults(results);
        if (!_statusController.isClosed) {
          _statusController.add(online);
        }
      });
    }
    return _statusController.stream;
  }

  @override
  Future<bool> checkIsOnline() async {
    final results = await _connectivity.checkConnectivity();
    return _evaluateResults(results);
  }

  Future<bool> _evaluateResults(List<ConnectivityResult> results) async {
    final hasTransport = results.any((r) => r != ConnectivityResult.none);
    if (!hasTransport) return false;
    if (kIsWeb) return true;
    return _internetProbe();
  }

  static Future<bool> _defaultInternetProbe() async {
    try {
      final result = await InternetAddress.lookup('clients3.google.com')
          .timeout(const Duration(seconds: 2));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } on SocketException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _statusController.close();
  }
}
