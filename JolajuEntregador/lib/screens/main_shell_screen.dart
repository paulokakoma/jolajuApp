import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/delivery_notifier.dart';
import '../state/auth_controller.dart';
import '../state/delivery_controller.dart';
import '../widgets/sync_action_button.dart';
import 'deliveries_screen.dart';
import 'history_screen.dart';
import 'home_screen.dart';

class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;
  Timer? _syncTimer;

  static const _autoSyncInterval = Duration(minutes: 1);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(DeliveryNotifier.instance.init());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final driverId = context.read<AuthController>().currentDriver?.id ?? '';
      await context.read<DeliveryController>().loadDeliveries(driverId: driverId);
      if (!mounted) return;
      // Traz as entregas que a gestão atribuiu e repete ações que ficaram
      // no telemóvel por falta de rede. O botão de nuvem continua disponível.
      unawaited(syncSilently(context));
      _syncTimer ??= Timer.periodic(_autoSyncInterval, (_) {
        if (mounted) unawaited(syncSilently(context));
      });
    });
  }

  /// Ao voltar à app, traz logo as entregas novas (sem esperar pelo minuto).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(syncSilently(context));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _syncTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = context.watch<DeliveryController>().pendingCount;

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          HomeScreen(
            onGoToDeliveries: () => setState(() => _selectedIndex = 1),
          ),
          const DeliveriesScreen(),
          const HistoryScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Início',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: pendingCount > 0,
              label: Text('$pendingCount'),
              child: const Icon(Icons.local_shipping_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: pendingCount > 0,
              label: Text('$pendingCount'),
              child: const Icon(Icons.local_shipping_rounded),
            ),
            label: 'Entregas',
          ),
          const NavigationDestination(
            icon: Icon(Icons.history_rounded),
            selectedIcon: Icon(Icons.history_rounded),
            label: 'Histórico',
          ),
        ],
      ),
    );
  }
}
