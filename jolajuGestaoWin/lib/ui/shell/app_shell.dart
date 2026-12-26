import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../widgets/sync_actions.dart';
import '../../app/app_dependencies.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/state/local_data_revision.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/repositories/dashboard_repository.dart';
import '../../data/sync/sync_service.dart';
import '../screens/bottles_screen.dart';
import '../screens/clients_screen.dart';
import '../screens/couriers_screen.dart';
import '../screens/dashboard_screen.dart';
import '../screens/deliveries_screen.dart';
import '../screens/finance_screen.dart';
import '../screens/orders_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/reports_screen.dart';
import '../screens/sync_screen.dart';
import '../screens/sms_screen.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/notification_bell.dart';
import '../widgets/sync_status_pill.dart';
import '../widgets/update_button.dart';

enum GestaoSection {
  dashboard('Painel', Icons.space_dashboard_outlined, Icons.space_dashboard),
  clients('Clientes', Icons.groups_outlined, Icons.groups),
  orders('Encomendas', Icons.receipt_long_outlined, Icons.receipt_long),
  deliveries('Entregas', Icons.local_shipping_outlined, Icons.local_shipping),
  couriers('Equipa', Icons.badge_outlined, Icons.badge),
  bottles('Garrafões', Icons.water_drop_outlined, Icons.water_drop),
  finance(
    'Financeiro',
    Icons.account_balance_wallet_outlined,
    Icons.account_balance_wallet,
  ),
  reports('Relatórios', Icons.insert_chart_outlined, Icons.insert_chart),
  sms('Mensagens SMS', Icons.sms_outlined, Icons.sms),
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

  /// Muda quando os dados mudam: recarrega o sino e as contagens.
  int _refreshRevision = 0;

  /// Muda só ao navegar e depois de sincronizar: recria o ecrã atual.
  int _screenRevision = 0;
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  String _globalQuery = '';
  Future<NavCounts>? _navCounts;
  Object? _navCountsKey;

  /// Recarrega as contagens da barra lateral quando os dados mudam.
  Future<NavCounts> _countsFor(SyncController sync) {
    final key = (_refreshRevision, sync.lastSyncedAt, sync.pendingCount);
    if (_navCounts == null || key != _navCountsKey) {
      _navCountsKey = key;
      _navCounts = context.read<AppDependencies>().dashboard.navCounts();
    }
    return _navCounts!;
  }

  Timer? _reconnectTimer;
  bool _reconnecting = false;

  @override
  void initState() {
    super.initState();
    // Com sessão offline, verifica o servidor a cada minuto e, quando volta,
    // passa a sessão a online e sincroniza sem pedir nada à pessoa.
    _reconnectTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _tryReconnect(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryReconnect());
  }

  Future<void> _tryReconnect() async {
    if (!mounted || _reconnecting) return;
    final auth = context.read<AuthController>();
    final api = context.read<AppDependencies>().api;
    final session = auth.session;
    // Só age sem sessão válida no servidor (offline ou token recusado).
    if (session == null || (!session.offline && api.hasSession)) return;
    _reconnecting = true;
    try {
      final sync = context.read<SyncController>();
      if (!await sync.testConnection() || !mounted) return;
      // Só retoma a sessão no servidor; sincronizar é sempre manual.
      await auth.tryGoOnline();
    } finally {
      _reconnecting = false;
    }
  }

  @override
  void dispose() {
    _reconnectTimer?.cancel();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool get _hasSearch => _current != GestaoSection.dashboard;

  void _navigate(GestaoSection next) {
    // Entregas vivem dentro das Encomendas.
    if (next == GestaoSection.deliveries) next = GestaoSection.orders;
    setState(() {
      _current = next;
      _refreshRevision++;
      _screenRevision++;
    });
  }

  /// Um ecrã alterou dados: atualiza o sino e as contagens. O próprio ecrã
  /// já recarrega, por isso não é recriado (evita usar um ecrã destruído).
  void _onDataChanged() {
    // Avisa todas as abas (incluindo as que não estão visíveis) de que os
    // dados locais mudaram. Não precisa de servidor nem de sincronização.
    context.read<LocalDataRevision>().changed();
    setState(() => _refreshRevision++);
  }

  /// Dados vindos de fora (sincronização): recria também o ecrã atual.
  void _triggerRefresh() {
    setState(() {
      _refreshRevision++;
      _screenRevision++;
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
      title: 'Terminar sessão?',
      message:
          'Os registos guardados localmente mantêm-se neste dispositivo e são '
          'sincronizados quando voltar a entrar.',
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
    final sidebarCollapsed = sidebar.collapsed || narrow;

    final sidebarWidth = sidebarCollapsed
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
                // Durante a animação a largura real fica atrás do estado
                // pedido; o conteúdo expandido só aparece quando cabe.
                child: LayoutBuilder(
                  builder: (context, box) {
                    final collapsed =
                        sidebarCollapsed ||
                        box.maxWidth < JolajuSizes.sidebarExpanded - 1;
                    return Column(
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
                              // As entregas fazem parte das encomendas.
                              for (final section in GestaoSection.values.where(
                                (s) => s != GestaoSection.deliveries,
                              )) ...[
                                if (section == GestaoSection.sync)
                                  _SidebarGroup(
                                    label: 'Administração',
                                    collapsed: collapsed,
                                  ),
                                FutureBuilder<NavCounts>(
                                  future: _countsFor(sync),
                                  builder: (context, counts) {
                                    final c = counts.data;
                                    return _SidebarNavItem(
                                      section: section,
                                      selected: _current == section,
                                      collapsed: collapsed,
                                      badgeCount: switch (section) {
                                        GestaoSection.sync => badgeCount,
                                        GestaoSection.orders =>
                                          c?.deliveriesOpen ?? 0,
                                        GestaoSection.deliveries =>
                                          c?.deliveriesOpen ?? 0,
                                        _ => 0,
                                      },
                                      onTap: () => _navigate(section),
                                    );
                                  },
                                ),
                              ],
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
                                                ?.copyWith(
                                                  color: tokens.textMuted,
                                                ),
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
                    );
                  },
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
                                    hintText:
                                        'Pesquisar em ${_current.label.toLowerCase()}',
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                      size: 18,
                                    ),
                                    suffixIcon: _globalQuery.isEmpty
                                        ? const _Kbd('Ctrl F')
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
                          const UpdateButton(),
                          const SyncStatusPill(),
                          const SizedBox(width: JolajuSpacing.x3),
                          NotificationBell(
                            refreshKey: _refreshRevision,
                            onNavigate: _navigate,
                          ),
                          const SizedBox(width: JolajuSpacing.x2),
                          _ProfileMenu(
                            name: auth.displayName,
                            role: auth.roleLabel,
                            themeMode: themeMode.mode,
                            onThemeMode: themeMode.setMode,
                            onLogout: _confirmLogout,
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
                            key: ValueKey('${_current.name}-$_screenRevision'),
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
        onDataChanged: _onDataChanged,
      ),
      GestaoSection.clients => ClientsScreen(
        initialQuery: _globalQuery,
        onDataChanged: _onDataChanged,
      ),
      GestaoSection.orders => OrdersScreen(
        initialQuery: _globalQuery,
        onDataChanged: _onDataChanged,
      ),
      GestaoSection.deliveries => DeliveriesScreen(
        initialQuery: _globalQuery,
        onDataChanged: _onDataChanged,
      ),
      GestaoSection.reports => const ReportsScreen(),
      GestaoSection.couriers => CouriersScreen(onDataChanged: _onDataChanged),
      GestaoSection.bottles => BottlesScreen(onDataChanged: _onDataChanged),
      GestaoSection.finance => FinanceScreen(onDataChanged: _onDataChanged),
      GestaoSection.sms => SmsScreen(onDataChanged: _onDataChanged),
      GestaoSection.sync => SyncScreen(onDataChanged: _onDataChanged),
      GestaoSection.settings => SettingsScreen(onDataChanged: _onDataChanged),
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

/// Título de grupo da barra lateral ("Administração").
class _SidebarGroup extends StatelessWidget {
  const _SidebarGroup({required this.label, required this.collapsed});

  final String label;
  final bool collapsed;

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    if (collapsed) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: JolajuSpacing.x3,
          vertical: JolajuSpacing.x3,
        ),
        child: Divider(height: 1, color: tokens.borderSubtle),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        JolajuSpacing.x3,
        JolajuSpacing.x5,
        JolajuSpacing.x3,
        JolajuSpacing.x2,
      ),
      child: Text(
        label.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: tokens.textMuted, letterSpacing: 0.4),
      ),
    );
  }
}

/// Indicação de atalho de teclado dentro de um campo.
class _Kbd extends StatelessWidget {
  const _Kbd(this.keys);

  final String keys;

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: JolajuSpacing.x2),
      child: Center(
        widthFactor: 1,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: tokens.surfaceSunken,
            borderRadius: JolajuRadius.allXs,
            border: Border.all(color: tokens.borderSubtle),
          ),
          child: Text(
            keys,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: tokens.textMuted),
          ),
        ),
      ),
    );
  }
}

/// Avatar da topbar: nome, papel, tema e terminar sessão.
class _ProfileMenu extends StatelessWidget {
  const _ProfileMenu({
    required this.name,
    required this.role,
    required this.themeMode,
    required this.onThemeMode,
    required this.onLogout,
  });

  final String name;
  final String role;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeMode;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);

    PopupMenuItem<VoidCallback> themeItem(
      ThemeMode mode,
      String label,
      IconData icon,
    ) => PopupMenuItem(
      value: () => onThemeMode(mode),
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: JolajuSpacing.x3),
          Expanded(child: Text(label)),
          if (themeMode == mode)
            Icon(
              Icons.check_rounded,
              size: 18,
              color: theme.colorScheme.primary,
            ),
        ],
      ),
    );

    return PopupMenuButton<VoidCallback>(
      tooltip: '$name · $role',
      position: PopupMenuPosition.under,
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        PopupMenuItem(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: tokens.textStrong,
                ),
              ),
              Text(
                role,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: tokens.textMuted,
                ),
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        themeItem(ThemeMode.light, 'Tema claro', Icons.light_mode_outlined),
        themeItem(ThemeMode.dark, 'Tema escuro', Icons.dark_mode_outlined),
        themeItem(
          ThemeMode.system,
          'Tema do sistema',
          Icons.brightness_auto_outlined,
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: onLogout,
          child: const Row(
            children: [
              Icon(Icons.logout_rounded, size: 20),
              SizedBox(width: JolajuSpacing.x3),
              Text('Terminar sessão'),
            ],
          ),
        ),
      ],
      child: CircleAvatar(
        radius: 18,
        backgroundColor: theme.colorScheme.primaryContainer,
        child: Text(
          Formats.initials(name),
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onPrimaryContainer,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
