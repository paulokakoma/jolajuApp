import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../data/models/delivery.dart';

/// Avisa o entregador, no telemóvel, quando chega uma entrega nova
/// (ex.: cliente novo com plano registado na gestão).
class DeliveryNotifier {
  DeliveryNotifier._();
  static final instance = DeliveryNotifier._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _channel = AndroidNotificationDetails(
    'entregas_novas',
    'Entregas novas',
    channelDescription: 'Aviso quando a gestão marca uma entrega nova',
    importance: Importance.high,
    priority: Priority.high,
  );

  Future<void> init() async {
    if (_ready) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (_) {
      // Sem notificações (ex.: testes ou plataforma sem suporte).
    }
  }

  Future<void> newDeliveries(List<Delivery> fresh) async {
    if (!_ready || fresh.isEmpty) return;
    final title = fresh.length == 1
        ? 'Entrega nova: ${fresh.first.nomeCliente}'
        : '${fresh.length} entregas novas';
    final body = fresh.length == 1
        ? [
            if (fresh.first.quadra.isNotEmpty) fresh.first.quadra,
            if (fresh.first.telefone.isNotEmpty) fresh.first.telefone,
          ].join(' · ')
        : fresh.map((d) => d.nomeCliente).join(', ');
    try {
      await _plugin.show(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(android: _channel),
      );
    } catch (_) {}
  }
}
