import 'package:material_ui/material_ui.dart';

import 'screens/clients_tab.dart';
import 'screens/dashboard_tab.dart';
import 'screens/deliveries_tab.dart';
import 'screens/finance_tab.dart';
import 'screens/more_tab.dart';
import 'widgets/common.dart';

/// Navegação principal da gestão em Android.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _titles = [
    'Painel',
    'Entregas',
    'Clientes',
    'Financeiro',
    'Mais',
  ];

  void _go(int index) => setState(() => _index = index);

  @override
  Widget build(BuildContext context) {
    final tabs = [
      DashboardTab(onNavigate: _go),
      const DeliveriesTab(),
      const ClientsTab(),
      const FinanceTab(),
      const MoreTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
        actions: [
          const SyncButton(includeProblems: true),
        ],
      ),
      body: AnimatedSwitcher(
        duration: Motion.of(context, Motion.quick),
        child: KeyedSubtree(key: ValueKey(_index), child: tabs[_index]),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _go,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.space_dashboard_outlined),
            selectedIcon: Icon(Icons.space_dashboard),
            label: 'Painel',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_shipping_outlined),
            selectedIcon: Icon(Icons.local_shipping),
            label: 'Entregas',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
            label: 'Clientes',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet),
            label: 'Financeiro',
          ),
          NavigationDestination(icon: Icon(Icons.more_horiz), label: 'Mais'),
        ],
      ),
    );
  }
}
