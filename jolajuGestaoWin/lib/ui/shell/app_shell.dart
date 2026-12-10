import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../widgets/sync_actions.dart';
import '../../app/app_dependencies.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/sync/sync_service.dart';
import '../screens/bottles_screen.dart';
import '../screens/clients_screen.dart';
import '../screens/dashboard_screen.dart';
import '../screens/deliveries_screen.dart';
import '../screens/finance_screen.dart';
import '../screens/orders_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/reports_screen.dart';
import '../screens/sync_screen.dart';
import '../screens/users_screen.dart';
import '../screens/whatsapp_screen.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/notification_bell.dart';
import '../widgets/sync_status_pill.dart';

enum GestaoSection {
  dashboard('Painel', Icons.space_dashboard_outlined, Icons.space_dashboard),
  clients('Clientes', Icons.groups_outlined, Icons.groups),
  orders('Encomendas', Icons.receipt_long_outlined, Icons.receipt_long),
  deliveries('Entregas', Icons.local_shipping_outlined, Icons.local_shipping),
  bottles('Garrafões', Icons.water_drop_outlined, Icons.water_drop),
  finance(
    'Financeiro',
    Icons.account_balance_wallet_outlined,
    Icons.account_balance_wallet,
  ),
  reports('Relatórios', Icons.insert_chart_outlined, Icons.insert_chart),
  whatsapp('WhatsApp', Icons.chat_outlined, Icons.chat),
  users('Utilizadores', Icons.badge_outlined, Icons.badge),
  sync('Sincronização', Icons.sync_outlined, Icons.sync),
  settings('Configurações', Icons.settings_outlined, Icons.settings);

  const GestaoSection(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class _FocusSearchIntent extends Intent {
  const _FocusSearchIntent();
}

class _SyncNowIntent extends Intent {
  const _SyncNowIntent();
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  GestaoSection _current = GestaoSection.dashboard;
  int _refreshRevision = 0;
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  String _globalQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool get _hasSearch => _current != GestaoSection.dashboard;

  void _navigate(GestaoSection next) {
    setState(() {
      _current = next;
      _refreshRevision++;
    });
  }

  void _triggerRefresh() {
    setState(() {
      _refreshRevision++;
    });
  }

  Future<void> _runSync() async {
    await syncWithLogin(context);
    if (!mounted) return;
    _triggerRefresh();
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Terminar sessão',
      message: 'Os registos guardados localmente mantêm-se neste dispositivo. Pretende sair da sua conta?',
      confirmLabel: 'Terminar sessão',
    );
    if (!confirmed || !mounted) return;
    await context.read<AuthController>().logout();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final sidebar = context.watch<SidebarController>();
    final themeMode = context.watch<ThemeModeController>();
    final auth = context.watch<AuthController>();
    final sync = context.watch<SyncController>();

    // Em janelas estreitas a barra lateral fica recolhida para dar espaço
    // ao conteúdo; a preferência do utilizador volta a aplicar-se ao alargar.
    final narrow =
        MediaQuery.sizeOf(context).width < JolajuSizes.sidebarAutoCollapse;
    final collapsed = sidebar.collapsed || narrow;

    final sidebarWidth = collapsed
        ? JolajuSizes.sidebarCollapsed
        : JolajuSizes.sidebarExpanded;

    final badgeCount = sync.pendingCount + sync.attentionCount;

    return Shortcuts(
      shortcuts: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            const _FocusSearchIntent(),
        const SingleActivator(LogicalKeyboardKey.keyR, control: true):
            const _SyncNowIntent(),
      },
      child: Actions(
        actions: {
          _FocusSearchIntent: CallbackAction<_FocusSearchIntent>(
            onInvoke: (_) {
              if (_hasSearch) _searchFocusNode.requestFocus();
              return null;
            },
          ),
          _SyncNowIntent: CallbackAction<_SyncNowIntent>(
            onInvoke: (_) {
              _runSync();
              return null;
            },
          ),
        },
        child: Scaffold(
          backgroundColor: tokens.canvas,
          body: Row(
            children: [
              // Sidebar fixa e colapsável
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                width: sidebarWidth,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(right: BorderSide(color: tokens.borderSubtle)),
                ),
                child: Column(
                  children: [
                    // Cabeçalho da sidebar
                    Container(
                      height: JolajuSizes.topbar,
                      padding: EdgeInsets.symmetric(
                        horizontal: collapsed
                            ? JolajuSpacing.x2
                            : JolajuSpacing.x4,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: tokens.borderSubtle),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: collapsed
                            ? MainAxisAlignment.center
                            : MainAxisAlignment.spaceBetween,
                        children: [
                          if (!collapsed)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: JolajuSpacing.x2,
                                vertical: JolajuSpacing.x1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: JolajuRadius.allSm,
                              ),
                              child: Image.asset(
                                'assets/images/logo.png',
                                width: 120,
                                height: 38,
                                fit: BoxFit.contain,
                                semanticLabel: 'Jolaju',
                              ),
                            ),
                          IconButton(
                            tooltip: narrow
                                ? 'Alargue a janela para expandir a barra lateral'
                                : collapsed
                                ? 'Expandir barra lateral'
                                : 'Recolher barra lateral',
                            onPressed: narrow ? null : sidebar.toggle,
                            icon: Icon(
                              collapsed
                                  ? Icons.menu_open_rounded
                                  : Icons.chevron_left_rounded,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Navegação principal
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.symmetric(
                          horizontal: JolajuSpacing.x2,
                          vertical: JolajuSpacing.x3,
                        ),
                        children: [
                          for (final section in GestaoSection.values)
                            _SidebarNavItem(
                              section: section,
                              selected: _current == section,
                              collapsed: collapsed,
                              badgeCount: section == GestaoSection.sync
                                  ? badgeCount
                                  : 0,
                              onTap: () => _navigate(section),
                            ),
                        ],
                      ),
                    ),
                    // Rodapé de perfil
                    Divider(height: 1, color: tokens.borderSubtle),
                    Padding(
                      padding: const EdgeInsets.all(JolajuSpacing.x3),
                      child: collapsed
                          ? Tooltip(
                              message:
                                  '${auth.displayName} (${auth.roleLabel}) — Terminar sessão',
                              child: IconButton(
                                onPressed: _confirmLogout,
                                icon: const Icon(Icons.logout_rounded),
                              ),
                            )
                          : Row(
                              children: [
                                CircleAvatar(
                                  radius: 18,
                                  backgroundColor:
                                      theme.colorScheme.primaryContainer,
                                  child: Text(
                                    Formats.initials(auth.displayName),
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: theme
                                              .colorScheme
                                              .onPrimaryContainer,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                                const SizedBox(width: JolajuSpacing.x3),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        auth.displayName,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              color: tokens.textStrong,
                                            ),
                                      ),
                                      Text(
                                        auth.roleLabel,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(color: tokens.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Terminar sessão',
                                  onPressed: _confirmLogout,
                                  icon: const Icon(
                                    Icons.logout_rounded,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
              // Área principal
              Expanded(
                child: Column(
                  children: [
                    // Topbar fixa (64 px)
                    Container(
                      height: JolajuSizes.topbar,
                      padding: const EdgeInsets.symmetric(
                        horizontal: JolajuSpacing.x6,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        border: Border(
                          bottom: BorderSide(color: tokens.borderSubtle),
                        ),
                      ),
                      child: Row(
                        children: [
                          Text(
                            _current.label,
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: tokens.textStrong,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          // O painel não tem pesquisa: só os ecrãs com listas a usam.
                          if (_hasSearch) ...[
                            const SizedBox(width: JolajuSpacing.x6),
                            // Pesquisa rápida: encolhe em janelas estreitas.
                            Flexible(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 340,
                                ),
                                child: TextField(
                                  controller: _searchController,
                                  focusNode: _searchFocusNode,
                                  onChanged: (value) {
                                    setState(() {
                                      _globalQuery = value;
                                    });
                                  },
                                  decoration: InputDecoration(
                                    hintText: 'Pesquisar... (Ctrl+F)',
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                      size: 18,
                                    ),
                                    suffixIcon: _globalQuery.isEmpty
                                        ? null
                                        : IconButton(
                                            tooltip: 'Limpar pesquisa',
                                            onPressed: () {
                                              _searchController.clear();
                                              setState(() => _globalQuery = '');
                                            },
                                            icon: const Icon(
                                              Icons.close,
                                              size: 16,
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const Spacer(),
                          if (auth.session?.offline == true) ...[
                            Tooltip(
                              message:
                                  auth.notice ??
                                  'Termine a sessão e volte a entrar com '
                                      'internet para sincronizar.',
                              child: Container(
                                height: 36,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: JolajuSpacing.x3,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.neutralContainer,
                                  borderRadius: JolajuRadius.allPill,
                                  border: Border.all(
                                    color: tokens.textBody.withValues(
                                      alpha: 0.25,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.cloud_off_outlined,
                                      size: 16,
                                      color: tokens.textBody,
                                    ),
                                    const SizedBox(width: JolajuSpacing.x2),
                                    Text(
                                      'Sessão offline',
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(color: tokens.textBody),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: JolajuSpacing.x3),
                          ],
                          SyncStatusPill(
                            onOpenSync: () => _navigate(GestaoSection.sync),
                          ),
                          const SizedBox(width: JolajuSpacing.x3),
                          Tooltip(
                            message: switch (themeMode.mode) {
                              ThemeMode.light => 'Tema: Claro (mudar)',
                              ThemeMode.dark => 'Tema: Escuro (mudar)',
                              ThemeMode.system => 'Tema: Sistema (mudar)',
                            },
                            child: IconButton(
                              onPressed: themeMode.cycle,
                              icon: Icon(switch (themeMode.mode) {
                                ThemeMode.light => Icons.light_mode_outlined,
                                ThemeMode.dark => Icons.dark_mode_outlined,
                                ThemeMode.system =>
                                  Icons.brightness_auto_outlined,
                              }),
                            ),
                          ),
                          const SizedBox(width: JolajuSpacing.x1),
                          NotificationBell(
                            refreshKey: _refreshRevision,
                            onNavigate: _navigate,
                          ),
                        ],
                      ),
                    ),
                    // Conteúdo
                    Expanded(
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: JolajuSizes.contentMax,
                          ),
                          child: KeyedSubtree(
                            key: ValueKey('${_current.name}-$_refreshRevision'),
                            child: _buildCurrentScreen(),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentScreen() {
    return switch (_current) {
      GestaoSection.dashboard => DashboardScreen(
        onNavigate: _navigate,
        onDataChanged: _triggerRefresh,
      ),
      GestaoSection.clients => ClientsScreen(
        initialQuery: _globalQuery,
        onDataChanged: _triggerRefresh,
      ),
      GestaoSection.orders => OrdersScreen(
        initialQuery: _globalQuery,
        onDataChanged: _triggerRefresh,
      ),
      GestaoSection.deliveries => DeliveriesScreen(
        initialQuery: _globalQuery,
        onDataChanged: _triggerRefresh,
      ),
      GestaoSection.users => UsersScreen(onDataChanged: _triggerRefresh),
      GestaoSection.reports => const ReportsScreen(),
      GestaoSection.bottles => BottlesScreen(onDataChanged: _triggerRefresh),
      GestaoSection.finance => FinanceScreen(onDataChanged: _triggerRefresh),
      GestaoSection.whatsapp => WhatsAppScreen(
        initialQuery: _globalQuery,
        onDataChanged: _triggerRefresh,
      ),
      GestaoSection.sync => SyncScreen(onDataChanged: _triggerRefresh),
      GestaoSection.settings => SettingsScreen(onDataChanged: _triggerRefresh),
    };
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    required this.section,
    required this.selected,
    required this.collapsed,
    required this.badgeCount,
    required this.onTap,
  });

  final GestaoSection section;
  final bool selected;
  final bool collapsed;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final scheme = theme.colorScheme;

    final fg = selected ? scheme.primary : tokens.textBody;
    final bg = selected ? scheme.primaryContainer : Colors.transparent;

    final tile = Material(
      color: bg,
      borderRadius: JolajuRadius.allMd,
      child: InkWell(
        onTap: onTap,
        borderRadius: JolajuRadius.allMd,
        child: Container(
          height: 44,
          padding: EdgeInsets.symmetric(
            horizontal: collapsed ? JolajuSpacing.x2 : JolajuSpacing.x3,
          ),
          child: Row(
            mainAxisAlignment: collapsed
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              Icon(
                selected ? section.selectedIcon : section.icon,
                size: 20,
                color: fg,
              ),
              if (!collapsed) ...[
                const SizedBox(width: JolajuSpacing.x3),
                Expanded(
                  child: Text(
                    section.label,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: selected ? scheme.onPrimaryContainer : fg,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (badgeCount > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: JolajuSpacing.x2,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.warningContainer,
                      borderRadius: JolajuRadius.allPill,
                    ),
                    child: Text(
                      '$badgeCount',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: tokens.onWarningContainer,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );

    final wrapped = collapsed
        ? Tooltip(message: section.label, child: tile)
        : tile;

    return Padding(
      padding: const EdgeInsets.only(bottom: JolajuSpacing.x1),
      child: wrapped,
    );
  }
}
