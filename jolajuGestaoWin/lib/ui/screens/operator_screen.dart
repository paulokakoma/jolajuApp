import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utils/phone_normalizer.dart';
import '../../data/models/client.dart';
import '../../data/models/delivery.dart';
import '../../data/models/finance.dart';
import '../../data/repositories/quick_sale.dart';
import '../widgets/mark_delivered.dart';
import '../widgets/empty_state.dart';
import '../widgets/status_chip.dart';
import '../widgets/jolaju_snackbar.dart';
import '../widgets/sync_status_pill.dart';
import '../widgets/update_button.dart';

/// Secções do operador (vendas rápidas e cadastro porta-a-porta).
enum OperatorSection {
  sale('Venda rápida', Icons.point_of_sale_outlined, Icons.point_of_sale),
  deliveries(
    'Entregas do dia',
    Icons.local_shipping_outlined,
    Icons.local_shipping,
  ),
  newClient(
    'Novo cliente',
    Icons.person_add_alt_outlined,
    Icons.person_add_alt_1,
  ),
  clients('Clientes', Icons.groups_outlined, Icons.groups),
  today('Vendas de hoje', Icons.receipt_long_outlined, Icons.receipt_long);

  const OperatorSection(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Ecrã do operador (perfil OPERATOR), com menu lateral próprio. O conteúdo
/// de cada secção é construído a seguir.
class OperatorScreen extends StatefulWidget {
  const OperatorScreen({super.key});

  @override
  State<OperatorScreen> createState() => _OperatorScreenState();
}

class _OperatorScreenState extends State<OperatorScreen> {
  OperatorSection _section = OperatorSection.sale;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final auth = context.watch<AuthController>();
    return Scaffold(
      backgroundColor: tokens.canvas,
      body: Row(
        children: [
          Container(
            width: JolajuSizes.sidebarExpanded,
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              border: Border(right: BorderSide(color: tokens.borderSubtle)),
            ),
            child: Column(
              children: [
                Container(
                  height: JolajuSizes.topbar,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(
                    horizontal: JolajuSpacing.x4,
                  ),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: tokens.borderSubtle),
                    ),
                  ),
                  child: Container(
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
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: JolajuSpacing.x2,
                      vertical: JolajuSpacing.x3,
                    ),
                    children: [
                      for (final s in OperatorSection.values)
                        _NavItem(
                          section: s,
                          selected: s == _section,
                          onTap: () => setState(() => _section = s),
                        ),
                    ],
                  ),
                ),
                Divider(height: 1, color: tokens.borderSubtle),
                Padding(
                  padding: const EdgeInsets.all(JolajuSpacing.x3),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        child: Text(
                          auth.displayName.isEmpty
                              ? '?'
                              : auth.displayName[0].toUpperCase(),
                        ),
                      ),
                      const SizedBox(width: JolajuSpacing.x3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              auth.displayName,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelLarge,
                            ),
                            Text(
                              'Operador',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: tokens.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Sair',
                        onPressed: auth.logout,
                        icon: const Icon(Icons.logout_rounded),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: JolajuSizes.topbar,
                  alignment: Alignment.centerLeft,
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
                      Expanded(
                        child: Text(
                          _section.label,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      // Sincronizar é sempre manual: um clique aqui.
                      const UpdateButton(),
                      const SyncStatusPill(),
                    ],
                  ),
                ),
                Expanded(
                  child: switch (_section) {
                    OperatorSection.sale => const _QuickSaleView(),
                    OperatorSection.deliveries => const _TodayDeliveriesView(),
                    OperatorSection.newClient => const _NewClientView(),
                    OperatorSection.clients => const _ClientsView(),
                    OperatorSection.today => const _TodaySalesView(),
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.section,
    required this.selected,
    required this.onTap,
  });

  final OperatorSection section;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final scheme = theme.colorScheme;
    final fg = selected ? scheme.primary : tokens.textBody;
    return Padding(
      padding: const EdgeInsets.only(bottom: JolajuSpacing.x1),
      child: Material(
        color: selected ? scheme.primaryContainer : Colors.transparent,
        borderRadius: JolajuRadius.allMd,
        child: InkWell(
          onTap: onTap,
          borderRadius: JolajuRadius.allMd,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: JolajuSpacing.x3),
            child: Row(
              children: [
                Icon(
                  selected ? section.selectedIcon : section.icon,
                  size: 20,
                  color: fg,
                ),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Venda rápida: cartões para 5 L, 6 L, 10 L e 20 L; um clique pede confirmação.
/// As vendas ficam no computador e o total de hoje acumula.
class _QuickSaleView extends StatefulWidget {
  const _QuickSaleView();

  @override
  State<_QuickSaleView> createState() => _QuickSaleViewState();
}

class _QuickSaleViewState extends State<_QuickSaleView> {
  late final QuickSales _sales;
  Map<String, double> _prices = const {};
  QuickSaleTotals _today = const QuickSaleTotals(0, 0, {});

  @override
  void initState() {
    super.initState();
    final deps = context.read<AppDependencies>();
    _sales = QuickSales(finance: deps.finance, settings: deps.settings);
    _load();
  }

  Future<void> _load() async {
    final prices = await _sales.prices();
    final today = await _sales.today();
    if (!mounted) return;
    setState(() {
      _prices = prices;
      _today = today;
    });
  }

  Future<void> _sell(QuickProduct product) async {
    final price = _prices[product.id] ?? product.defaultPrice;
    final confirmation = await _confirmSale(context, product.label, price);
    if (confirmation == null || !mounted) return;
    final (quantity, paymentMethod) = confirmation;
    final deps = context.read<AppDependencies>();
    final seller = context.read<AuthController>().displayName;
    await _sales.sell(
      product,
      price,
      quantity,
      seller,
      paymentMethod: paymentMethod,
    );
    unawaited(deps.sync.refreshCounts());
    await _load();
    if (mounted) {
      showJolajuSnack(
        context,
        '$quantity × ${product.label} · ${Formats.money(price * quantity)}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return ListView(
      padding: const EdgeInsets.all(JolajuSpacing.x6),
      children: [
        Row(
          children: [
            for (final p in QuickProduct.all) ...[
              if (p != QuickProduct.all.first)
                const SizedBox(width: JolajuSpacing.x5),
              Expanded(
                child: Material(
                  color: theme.colorScheme.surface,
                  borderRadius: JolajuRadius.allLg,
                  child: InkWell(
                    borderRadius: JolajuRadius.allLg,
                    onTap: () => _sell(p),
                    child: Container(
                      height: 200,
                      decoration: BoxDecoration(
                        borderRadius: JolajuRadius.allLg,
                        border: Border.all(color: tokens.borderSubtle),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.water_drop_outlined,
                            size: 36,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(height: JolajuSpacing.x3),
                          Text(
                            p.label,
                            style: theme.textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: tokens.textStrong,
                            ),
                          ),
                          const SizedBox(height: JolajuSpacing.x1),
                          Text(
                            Formats.money(_prices[p.id] ?? p.defaultPrice),
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: tokens.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: JolajuSpacing.x6),
        Text(
          'Total de hoje',
          style: theme.textTheme.labelLarge?.copyWith(color: tokens.textMuted),
        ),
        Text(
          Formats.money(_today.total),
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: tokens.textStrong,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          _today.count == 0
              ? 'Ainda sem vendas hoje'
              : '${_today.count} ${_today.count == 1 ? 'venda' : 'vendas'} · '
                    'bidões: '
                    '${[for (final p in QuickProduct.all)
                      if ((_today.bySize[p.label] ?? 0) > 0) '${_today.bySize[p.label]} × ${p.label}'].join(' · ')}',
          style: theme.textTheme.bodyMedium?.copyWith(color: tokens.textMuted),
        ),
      ],
    );
  }
}

/// Confirmação da venda: grande, animada, verde para confirmar e vermelho
/// para cancelar, com a quantidade de bidões (1 por omissão). Devolve a
/// quantidade confirmada, ou `null`. Enter confirma; Esc ou clicar fora
/// cancela.
Future<(int, PaymentMethod)?> _confirmSale(
  BuildContext context,
  String label,
  double price,
) async {
  final reduceMotion = MediaQuery.of(context).disableAnimations;
  return showGeneralDialog<(int, PaymentMethod)>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cancelar',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: Duration(milliseconds: reduceMotion ? 1 : 280),
    pageBuilder: (context, _, _) =>
        _SaleConfirmDialog(label: label, price: price),
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween(begin: 0.88, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _SaleConfirmDialog extends StatefulWidget {
  const _SaleConfirmDialog({required this.label, required this.price});

  final String label;
  final double price;

  @override
  State<_SaleConfirmDialog> createState() => _SaleConfirmDialogState();
}

class _SaleConfirmDialogState extends State<_SaleConfirmDialog> {
  int _quantity = 1;
  PaymentMethod _paymentMethod = PaymentMethod.dinheiro;

  String get label => widget.label;
  double get price => widget.price;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    Widget button({
      required String text,
      required IconData icon,
      required Color bg,
      required Color fg,
      required (int, PaymentMethod)? value,
      bool autofocus = false,
    }) => Expanded(
      child: SizedBox(
        height: 60,
        child: FilledButton.icon(
          autofocus: autofocus,
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: fg,
            shape: RoundedRectangleBorder(borderRadius: JolajuRadius.allMd),
            textStyle: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          onPressed: () => Navigator.of(context).pop(value),
          icon: Icon(icon, size: 24),
          label: Text(text),
        ),
      ),
    );

    return Center(
      child: Material(
        color: theme.colorScheme.surface,
        borderRadius: JolajuRadius.allLg,
        elevation: 12,
        child: SizedBox(
          width: 460,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              JolajuSpacing.x8,
              JolajuSpacing.x8,
              JolajuSpacing.x8,
              JolajuSpacing.x6,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Gota que "enche" ao abrir.
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: reduceMotion ? 1 : 0.6, end: 1),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.elasticOut,
                  builder: (context, v, child) =>
                      Transform.scale(scale: v, child: child),
                  child: Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: tokens.successContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.water_drop_rounded,
                      size: 44,
                      color: tokens.success,
                    ),
                  ),
                ),
                const SizedBox(height: JolajuSpacing.x5),
                Text(
                  'Confirmar venda',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
                const SizedBox(height: JolajuSpacing.x2),
                Text(
                  'Água $label',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: tokens.textStrong,
                  ),
                ),
                const SizedBox(height: JolajuSpacing.x2),
                const SizedBox(height: JolajuSpacing.x4),
                Wrap(
                  spacing: JolajuSpacing.x2,
                  runSpacing: JolajuSpacing.x1,
                  children: [
                    ChoiceChip(
                      avatar: const Icon(Icons.payments_outlined, size: 18),
                      label: const Text('Cash'),
                      selected: _paymentMethod == PaymentMethod.dinheiro,
                      onSelected: (_) => setState(
                        () => _paymentMethod = PaymentMethod.dinheiro,
                      ),
                    ),
                    ChoiceChip(
                      avatar: const Icon(Icons.credit_card_outlined, size: 18),
                      label: const Text('TPA'),
                      selected: _paymentMethod == PaymentMethod.multicaixa,
                      onSelected: (_) => setState(
                        () => _paymentMethod = PaymentMethod.multicaixa,
                      ),
                    ),
                    ChoiceChip(
                      avatar: const Icon(
                        Icons.account_balance_outlined,
                        size: 18,
                      ),
                      label: const Text('Transferência'),
                      selected: _paymentMethod == PaymentMethod.transferencia,
                      onSelected: (_) => setState(
                        () => _paymentMethod = PaymentMethod.transferencia,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: JolajuSpacing.x4),
                // Quantos bidões vai abastecer (1 por omissão).
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton.filledTonal(
                      iconSize: 28,
                      tooltip: 'Menos',
                      onPressed: _quantity > 1
                          ? () => setState(() => _quantity--)
                          : null,
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    SizedBox(
                      width: 120,
                      child: Column(
                        children: [
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 160),
                            transitionBuilder: (child, a) =>
                                ScaleTransition(scale: a, child: child),
                            child: Text(
                              '$_quantity',
                              key: ValueKey(_quantity),
                              style: theme.textTheme.displaySmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: tokens.textStrong,
                              ),
                            ),
                          ),
                          Text(
                            _quantity == 1 ? 'bidão' : 'bidões',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: tokens.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      iconSize: 28,
                      tooltip: 'Mais',
                      onPressed: () => setState(() => _quantity++),
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: JolajuSpacing.x4),
                if (_quantity > 1)
                  Text(
                    '$_quantity × ${Formats.money(price)}',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: tokens.textMuted,
                    ),
                  ),
                Text(
                  Formats.money(price * _quantity),
                  style: theme.textTheme.displayMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: tokens.success,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: JolajuSpacing.x8),
                Row(
                  children: [
                    button(
                      text: 'Cancelar',
                      icon: Icons.close_rounded,
                      bg: tokens.danger,
                      fg: tokens.onDanger,
                      value: null,
                    ),
                    const SizedBox(width: JolajuSpacing.x4),
                    button(
                      text: 'Confirmar',
                      icon: Icons.check_rounded,
                      bg: tokens.success,
                      fg: tokens.onSuccess,
                      value: (_quantity, _paymentMethod),
                      autofocus: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Entregas de hoje (e as expiradas ainda por resolver), da base local.
class _TodayDeliveriesView extends StatefulWidget {
  const _TodayDeliveriesView();

  @override
  State<_TodayDeliveriesView> createState() => _TodayDeliveriesViewState();
}

class _TodayDeliveriesViewState extends State<_TodayDeliveriesView> {
  static const _pageSize = 10;
  List<Delivery>? _items;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _load() async {
    final all = await context.read<AppDependencies>().deliveries.list();
    final now = DateTime.now();
    final items =
        all
            .where(
              (d) =>
                  _sameDay(d.scheduledAt.toLocal(), now) ||
                  d.deadlineAt(now) == DeliveryDeadline.expired,
            )
            .toList()
          ..sort((a, b) {
            // Expiradas primeiro; depois pela hora.
            final ea = a.deadline == DeliveryDeadline.expired ? 0 : 1;
            final eb = b.deadline == DeliveryDeadline.expired ? 0 : 1;
            if (ea != eb) return ea - eb;
            return a.scheduledAt.compareTo(b.scheduledAt);
          });
    // Uma por cliente: só a próxima por fazer (a mais antiga). A seguinte
    // aparece quando esta for entregue.
    final seen = <String>{};
    items.retainWhere((d) => !_open(d) || seen.add(d.clientId));
    if (mounted) {
      setState(() {
        _items = items;
        final pages = (items.length / _pageSize).ceil();
        if (_page >= pages) _page = pages == 0 ? 0 : pages - 1;
      });
    }
  }

  static bool _open(Delivery d) =>
      d.status == DeliveryStatus.agendada ||
      d.status == DeliveryStatus.emRota ||
      d.status == DeliveryStatus.remarcada;

  /// Remarca para outra data, com motivo (fica no histórico da entrega).
  Future<void> _reschedule(Delivery d) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
      helpText: 'Nova data para ${d.code}',
    );
    if (date == null || !mounted) return;
    final reasonCtrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Motivo da remarcação'),
        content: TextField(
          controller: reasonCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Motivo',
            hintText: 'Ex.: cliente pediu para amanhã',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final text = reasonCtrl.text.trim();
              if (text.isNotEmpty) Navigator.of(dialogContext).pop(text);
            },
            child: const Text('Remarcar'),
          ),
        ],
      ),
    );
    reasonCtrl.dispose();
    if (reason == null || !mounted) return;
    final deps = context.read<AppDependencies>();
    final at = d.scheduledAt.toLocal();
    try {
      await deps.deliveries.changeStatus(
        d,
        DeliveryStatus.remarcada,
        notes: reason,
        rescheduledFor: DateTime(
          date.year,
          date.month,
          date.day,
          at.hour,
          at.minute,
        ),
      );
      unawaited(deps.sync.refreshCounts());
      await _load();
      if (mounted) {
        showJolajuSnack(
          context,
          '${d.code} remarcada para ${Formats.date(date)}.',
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        showJolajuSnack(context, e.message, icon: Icons.error_outline_rounded);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) {
      return const EmptyState(
        icon: Icons.local_shipping_outlined,
        title: 'Sem entregas hoje',
        message: 'As entregas agendadas para hoje aparecem aqui.',
      );
    }
    final done = items
        .where((d) => d.status == DeliveryStatus.concluida)
        .length;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(JolajuSpacing.x6),
        children: [
          Text(
            '$done de ${items.length} concluídas',
            style: theme.textTheme.titleMedium?.copyWith(
              color: tokens.textMuted,
            ),
          ),
          const SizedBox(height: JolajuSpacing.x3),
          for (final d in items.skip(_page * _pageSize).take(_pageSize))
            Container(
              margin: const EdgeInsets.only(bottom: JolajuSpacing.x2),
              decoration: BoxDecoration(
                borderRadius: JolajuRadius.allMd,
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: ListTile(
                tileColor: theme.colorScheme.surface,
                shape: RoundedRectangleBorder(borderRadius: JolajuRadius.allMd),
                title: Text(d.clientName),
                subtitle: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: _when(d),
                        style: _late(d) > 0
                            ? const TextStyle(
                                color: JolajuColors.danger,
                                fontWeight: FontWeight.w600,
                              )
                            : null,
                      ),
                      TextSpan(
                        text: [
                          '',
                          if (d.clientPhone.isNotEmpty) d.clientPhone,
                          if (d.courierName.isNotEmpty) d.courierName,
                        ].join(' · '),
                      ),
                    ],
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _statusChip(d),
                    // Sempre no mesmo sítio: inativos numa entrega já feita.
                    const SizedBox(width: JolajuSpacing.x3),
                    FilledButton.icon(
                      onPressed: _open(d)
                          ? () async {
                              if (await confirmMarkDelivered(context, d)) {
                                await _load();
                              }
                            }
                          : null,
                      icon: const Icon(Icons.local_shipping_outlined, size: 18),
                      label: const Text('Fazer entrega'),
                    ),
                    const SizedBox(width: JolajuSpacing.x2),
                    OutlinedButton.icon(
                      onPressed: _open(d) ? () => _reschedule(d) : null,
                      icon: const Icon(Icons.event_repeat, size: 18),
                      label: const Text('Remarcar'),
                    ),
                  ],
                ),
              ),
            ),
          if (items.length > _pageSize) ...[
            const SizedBox(height: JolajuSpacing.x3),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _page > 0 ? () => setState(() => _page--) : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                  label: const Text('Anterior'),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: JolajuSpacing.x4,
                  ),
                  child: Text(
                    'Página ${_page + 1} de ${(items.length / _pageSize).ceil()}',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: (_page + 1) * _pageSize < items.length
                      ? () => setState(() => _page++)
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                  label: const Text('Seguinte'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Dias de atraso de uma entrega por fazer (0 = hoje ou futura).
  static int _late(Delivery d) {
    if (!_open(d)) return 0;
    final at = d.scheduledAt.toLocal();
    final now = DateTime.now();
    return DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(at.year, at.month, at.day)).inDays;
  }

  static String _when(Delivery d) {
    final late = _late(d);
    if (late <= 0) return _open(d) ? 'Hoje' : Formats.date(d.scheduledAt);
    return '${Formats.date(d.scheduledAt)} · atrasada '
        '${late == 1 ? '1 dia' : '$late dias'}';
  }

  static Widget _statusChip(Delivery d) {
    if (d.deadline == DeliveryDeadline.expired) {
      return const StatusChip(
        label: 'Atrasada',
        tone: SemanticTone.danger,
        icon: Icons.event_busy_outlined,
      );
    }
    final (tone, icon) = switch (d.status) {
      DeliveryStatus.concluida => (
        SemanticTone.success,
        Icons.check_circle_outline,
      ),
      DeliveryStatus.emRota => (
        SemanticTone.aqua,
        Icons.local_shipping_outlined,
      ),
      DeliveryStatus.falhada => (SemanticTone.danger, Icons.error_outline),
      DeliveryStatus.cancelada => (SemanticTone.neutral, Icons.cancel_outlined),
      _ => (SemanticTone.warning, Icons.schedule),
    };
    final label = switch (d.status) {
      DeliveryStatus.concluida => 'Entregue',
      DeliveryStatus.emRota => 'A caminho',
      DeliveryStatus.falhada => 'Falhou',
      DeliveryStatus.cancelada => 'Cancelada',
      _ => 'Por entregar',
    };
    return StatusChip(label: label, tone: tone, icon: icon);
  }
}

/// Novo cliente (porta-a-porta): nome, telefone, endereço da Caála e tipo
/// (subscrito com plano, ou anônimo sem contrato). Enquanto escreve, procura
/// na base local clientes com o mesmo nome ou telefone. Depois de gravar,
/// mantém a quadra para a casa seguinte.
class _NewClientView extends StatefulWidget {
  const _NewClientView();

  @override
  State<_NewClientView> createState() => _NewClientViewState();
}

class _NewClientViewState extends State<_NewClientView> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _block = TextEditingController();
  final _house = TextEditingController();
  final _apartment = TextEditingController();
  final _nameFocus = FocusNode();

  bool _building = false;
  bool _subscribed = true;
  String? _planId;
  List<Map<String, dynamic>> _plans = const [];

  List<Client> _sameName = const [];
  Client? _samePhone;
  Timer? _debounce;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    context.read<AppDependencies>().catalog.listPlans().then((plans) {
      if (!mounted) return;
      final active = plans.where((p) => p['active'] != false).toList();
      setState(() {
        _plans = active;
        // Por omissão: Plano Normal (6 000 Kz, de 5 em 5 dias).
        _planId ??=
            active.any((p) => p['id'] == '00000000-0000-4000-9000-000000000001')
            ? '00000000-0000-4000-9000-000000000001'
            : active.isEmpty
            ? null
            : active.first['id']?.toString();
      });
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [_name, _phone, _block, _house, _apartment]) {
      c.dispose();
    }
    _nameFocus.dispose();
    super.dispose();
  }

  /// Verifica (com uma pequena pausa) se o nome ou o telefone já existem.
  void _check() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      final clients = context.read<AppDependencies>().clients;
      final name = _name.text.trim();
      final phone = _validPhone.hasMatch(_phone.text)
          ? PhoneNormalizer.tryNormalize(_phone.text)
          : null;
      final byName = name.length >= 3
          ? await clients.list(query: name, limit: 5)
          : const <Client>[];
      final byPhone = phone == null ? null : await clients.findByPhone(phone);
      if (!mounted) return;
      setState(() {
        _sameName = byName
            .where((c) => c.name.toLowerCase().contains(name.toLowerCase()))
            .toList();
        _samePhone = byPhone;
      });
    });
  }

  static const _nameMax = 60;

  /// Nome com espaços normalizados.
  String get _cleanName => _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Pelo menos nome e apelido, cada um com 2 letras ou mais.
  bool get _hasTwoNames {
    final parts = _cleanName.split(' ');
    return parts.length >= 2 && parts.every((p) => p.length >= 2);
  }

  static final _vowel = RegExp(
    r"[aeiouyáàâãéèêíìîóòôõúùûü]",
    caseSensitive: false,
  );
  static final _consonantRun = RegExp(
    r"[bcdfghjklmnpqrstvwxzç]{4,}",
    caseSensitive: false,
  );
  static final _tripleLetter = RegExp(r"(.)\1\1", caseSensitive: false);
  // Começo com 3 consoantes só em casos reais (Ndjamba, Christopher…).
  static final _badStart = RegExp(
    r"^(?!ndj|chr|sch|str|spr|scr|nts|ngw|nkw|mbw)[bcdfghjklmnpqrstvwxzç]{3}",
    caseSensitive: false,
  );
  static final _badEnd = RegExp(
    r"[bcdfghjklmnpqrstvwxzç]{3}$",
    caseSensitive: false,
  );
  static final _qWithoutU = RegExp(r"q(?!u)", caseSensitive: false);

  /// Parece um nome a sério (rejeita "sxfasdfasnhg", "qwe", "asdf"): cada
  /// palavra (1.º, 2.º, 3.º nome…) tem vogais, no máximo 3 consoantes
  /// seguidas, não começa nem acaba com 3 consoantes, "q" só com "u", sem
  /// letras repetidas 3 vezes e, nas palavras longas, pelo menos 1 vogal em
  /// cada 4 letras. Aceita Nzinga, Mbuta, Ndjamba, Schmidt…
  static bool _plausibleWord(String word) {
    final w = word.replaceAll(RegExp(r"['-]"), '');
    if (w.isEmpty) return true;
    if (w.length > 20) return false;
    if (_vowel.allMatches(w).isEmpty) return false;
    final core = w.replaceFirst(
      RegExp(r'^(sch|chr)', caseSensitive: false),
      '',
    );
    if (_consonantRun.hasMatch(core) || _tripleLetter.hasMatch(w)) {
      return false;
    }
    if (_badStart.hasMatch(w) || _badEnd.hasMatch(w)) return false;
    if (_qWithoutU.hasMatch(w)) return false;
    if (core.length >= 5 &&
        _vowel.allMatches(core).length / core.length < 0.25) {
      return false;
    }
    return true;
  }

  bool get _plausibleName => _cleanName.split(' ').every(_plausibleWord);

  String? get _nameError => _cleanName.isNotEmpty && !_plausibleName
      ? 'Nome inválido: verifique a escrita'
      : null;

  String? get _nameHelper =>
      _cleanName.isNotEmpty && _plausibleName && !_hasTwoNames
      ? 'Escreva o nome e o apelido'
      : null;

  /// Telefone angolano: 9 dígitos, a começar por 9.
  static final _validPhone = RegExp(r'^9\d{8}$');

  String? get _phoneError {
    final d = _phone.text;
    if (d.isNotEmpty && !d.startsWith('9'))
      return 'O número deve começar por 9';
    return null;
  }

  String? get _phoneHelper {
    final d = _phone.text;
    if (d.isEmpty || !d.startsWith('9') || d.length == 9) return null;
    final left = 9 - d.length;
    return 'Faltam $left ${left == 1 ? 'dígito' : 'dígitos'}';
  }

  double get _planPrice {
    final p = _plans.where((p) => p['id']?.toString() == _planId).firstOrNull;
    return (p?['price'] as num?)?.toDouble() ?? 0;
  }

  Future<void> _save() async {
    final deps = context.read<AppDependencies>();
    final seller = context.read<AuthController>().displayName;
    final block = _block.text.trim();
    final house = _house.text.trim();
    final apt = _apartment.text.trim();
    String? error;
    if (!_plausibleName) {
      error = 'Nome inválido: verifique a escrita.';
    } else if (!_hasTwoNames) {
      error = 'Indique o nome e o apelido.';
    } else if (!_validPhone.hasMatch(_phone.text)) {
      error = 'Telefone inválido: 9 dígitos, a começar por 9.';
    } else if (_samePhone != null) {
      error = 'Este telefone já é de ${_samePhone!.name}.';
    } else if (!Caala.isValidQuadra(block)) {
      error = 'Indique o número da quadra.';
    } else if (house.isEmpty) {
      error = _building
          ? 'Indique o número do prédio.'
          : 'Indique o número da casa.';
    } else if (_building && apt.isEmpty) {
      error = 'Indique o número do apartamento.';
    } else if (_subscribed && _planId == null) {
      error = 'Escolha o plano.';
    }
    setState(() => _error = error);
    if (error != null) return;

    setState(() => _saving = true);
    try {
      final address = _building
          ? 'Quadra $block, Prédio $house, Ap. $apt'
          : 'Quadra $block, Casa $house';
      final client = await deps.clients.createLocal(
        name: _cleanName,
        phoneRaw: _phone.text,
        block: block,
        residenceType: _building ? ResidenceType.predio : ResidenceType.casa,
        building: house,
        apartment: _building ? apt : null,
        locationReference: address,
        consentOperational: true,
        source: ClientSource.portaAPorta,
        registeredBy: seller,
        customerType: _subscribed ? 'SUBSCRITO' : 'ANONIMO',
      );
      if (_subscribed) {
        await deps.catalog.subscribe(
          clientId: client.id,
          planId: _planId!,
          startsOn: DateTime.now(),
        );
      }
      if (_subscribed && _planPrice > 0) {
        await deps.finance.addMovement(
          type: MovementType.entrada,
          amount: _planPrice,
          category: 'Subscrição',
          description: 'Subscrição · ${client.name}',
          paymentMethod: PaymentMethod.dinheiro,
          responsible: seller,
          clientId: client.id,
        );
      }
      unawaited(deps.sync.refreshCounts());
      if (!mounted) return;
      showJolajuSnack(context, '${client.name} registado.');
      // Casa seguinte: mantém a quadra, o tipo e o plano.
      setState(() {
        _name.clear();
        _phone.clear();
        _house.clear();
        _apartment.clear();
        _sameName = const [];
        _samePhone = null;
      });
      _nameFocus.requestFocus();
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final scheme = theme.colorScheme;
    final gap = Padding(
      padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x5),
      child: Divider(height: 1, color: tokens.borderSubtle),
    );

    /// Título de cada bloco (ícone + nome), sem numeração.
    Widget step(IconData icon, String title) => Padding(
      padding: const EdgeInsets.only(bottom: JolajuSpacing.x3),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: JolajuRadius.allSm,
            ),
            child: Icon(icon, size: 18, color: scheme.primary),
          ),
          const SizedBox(width: JolajuSpacing.x3),
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: tokens.textStrong,
            ),
          ),
        ],
      ),
    );

    Widget hint(String text, Color color, IconData icon) => Padding(
      padding: const EdgeInsets.only(top: JolajuSpacing.x2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: JolajuSpacing.x2),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );

    final total = _subscribed ? _planPrice : 0;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(JolajuSpacing.x6),
            child: Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 600),
                padding: const EdgeInsets.all(JolajuSpacing.x8),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: JolajuRadius.allLg,
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    step(Icons.person_outline_rounded, 'Nome'),
                    TextField(
                      controller: _name,
                      focusNode: _nameFocus,
                      autofocus: true,
                      textCapitalization: TextCapitalization.words,
                      // Só letras (com acentos), espaços, hífen e apóstrofo; até 60.
                      maxLength: _nameMax,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r"[A-Za-zÀ-ÖØ-öø-ÿ' -]"),
                        ),
                      ],
                      decoration: InputDecoration(
                        hintText: 'Nome e apelido',
                        helperText: _nameHelper,
                        errorText: _nameError,
                      ),
                      onChanged: (_) {
                        setState(() {});
                        _check();
                      },
                    ),
                    if (_sameName.isNotEmpty)
                      hint(
                        'Já existe: ${_sameName.take(3).map((c) => '${c.name} (${c.phone}, Q${c.block})').join('; ')}',
                        tokens.warning,
                        Icons.info_outline_rounded,
                      ),
                    gap,
                    step(Icons.phone_outlined, 'Telefone'),
                    TextField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      // Só números, no máximo 9 dígitos (o +244 já vem fixo).
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(9),
                      ],
                      decoration: InputDecoration(
                        hintText: '923456789',
                        prefixText: '+244 ',
                        counterText: '',
                        errorText: _phoneError,
                        helperText: _phoneHelper,
                      ),
                      onChanged: (_) {
                        setState(() {});
                        _check();
                      },
                    ),
                    if (_samePhone != null)
                      hint(
                        'Este telefone já é de ${_samePhone!.name} (Quadra ${_samePhone!.block}).',
                        tokens.danger,
                        Icons.error_outline_rounded,
                      ),
                    gap,
                    step(Icons.place_outlined, 'Endereço'),
                    Row(
                      children: [
                        SizedBox(
                          width: 120,
                          child: TextField(
                            controller: _block,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(2),
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Quadra',
                            ),
                          ),
                        ),
                        const SizedBox(width: JolajuSpacing.x3),
                        Expanded(
                          child: _FieldToggle<bool>(
                            value: _building,
                            onChanged: (v) => setState(() => _building = v),
                            options: const [
                              (false, Icons.house_outlined, 'Casa'),
                              (true, Icons.apartment_outlined, 'Prédio'),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: JolajuSpacing.x3),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _house,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(4),
                            ],
                            decoration: InputDecoration(
                              labelText: _building
                                  ? 'Nº do prédio'
                                  : 'Nº da casa',
                            ),
                          ),
                        ),
                        if (_building) ...[
                          const SizedBox(width: JolajuSpacing.x3),
                          Expanded(
                            child: TextField(
                              controller: _apartment,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(4),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Nº do apartamento',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    gap,
                    step(Icons.badge_outlined, 'Tipo de cliente'),
                    _FieldToggle<bool>(
                      value: _subscribed,
                      onChanged: (v) => setState(() => _subscribed = v),
                      options: const [
                        (true, Icons.event_repeat, 'Subscrito'),
                        (false, Icons.water_drop_outlined, 'Anônimo'),
                      ],
                    ),
                    const SizedBox(height: JolajuSpacing.x3),
                    if (_subscribed)
                      DropdownButtonFormField<String>(
                        initialValue: _planId,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Plano'),
                        items: [
                          for (final p in _plans)
                            DropdownMenuItem(
                              value: p['id']?.toString(),
                              child: Text(
                                '${p['name']} · '
                                '${Formats.money((p['price'] as num?) ?? 0)}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(() => _planId = v),
                      )
                    else
                      Text(
                        'Sem contrato ou mensalidade. Pague apenas as entregas que solicitar.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    if (_error != null)
                      hint(_error!, tokens.danger, Icons.error_outline_rounded),
                  ],
                ),
              ),
            ),
          ),
        ),
        // Barra fixa: total e registar.
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: JolajuSpacing.x6,
            vertical: JolajuSpacing.x4,
          ),
          decoration: BoxDecoration(
            color: scheme.surface,
            border: Border(top: BorderSide(color: tokens.borderSubtle)),
          ),
          child: Row(
            children: [
              Text(
                _subscribed ? 'Total: ' : 'Sem pagamento agora',
                style: theme.textTheme.titleMedium,
              ),
              if (_subscribed)
                Text(
                  Formats.money(total),
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: tokens.textStrong,
                  ),
                ),
              const Spacer(),
              SizedBox(
                height: 52,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: tokens.success,
                    foregroundColor: tokens.onSuccess,
                    padding: const EdgeInsets.symmetric(
                      horizontal: JolajuSpacing.x6,
                    ),
                  ),
                  onPressed: _saving || _samePhone != null ? null : _save,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Registar cliente'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Escolha entre opções com o mesmo formato dos campos de texto (altura,
/// cantos e contorno); a opção escolhida fica realçada.
class _FieldToggle<T> extends StatelessWidget {
  const _FieldToggle({
    required this.value,
    required this.onChanged,
    required this.options,
  });

  final T value;
  final ValueChanged<T> onChanged;
  final List<(T, IconData, String)> options;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final scheme = theme.colorScheme;
    return Container(
      height: 50,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: theme.inputDecorationTheme.fillColor ?? scheme.surface,
        borderRadius: BorderRadius.circular(JolajuRadius.md),
        border: Border.all(color: tokens.borderDefault),
      ),
      child: Row(
        // Cada opção ocupa a altura toda da caixa.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (v, icon, label) in options)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                decoration: BoxDecoration(
                  color: v == value ? scheme.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(JolajuRadius.md - 3),
                  boxShadow: v == value
                      ? [
                          BoxShadow(
                            color: scheme.primary.withValues(alpha: 0.28),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(JolajuRadius.md - 3),
                  onTap: () => onChanged(v),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: 18,
                        color: v == value ? scheme.onPrimary : tokens.textMuted,
                      ),
                      const SizedBox(width: JolajuSpacing.x2),
                      Flexible(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: v == value
                                ? scheme.onPrimary
                                : tokens.textBody,
                            fontWeight: v == value
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Clientes (operador): pesquisa, filtro por tipo e lista paginada de 7 em
/// 7; tocar abre a ficha (só consulta). Tudo da base deste computador.
class _ClientsView extends StatefulWidget {
  const _ClientsView();

  @override
  State<_ClientsView> createState() => _ClientsViewState();
}

class _ClientRow {
  const _ClientRow(this.client, this.subscribed, this.subscription);
  final Client client;
  final bool subscribed;
  final Map<String, dynamic>? subscription;
}

class _ClientsViewState extends State<_ClientsView> {
  static const _pageSize = 10;
  final _search = TextEditingController();
  Timer? _debounce;
  String? _type; // null = todos; 'SUBSCRITO' / 'ANONIMO'
  int _page = 0;
  List<_ClientRow>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final deps = context.read<AppDependencies>();
    final term = _search.text.trim().toLowerCase();
    final rows = await deps.database.db.query(
      'clients',
      where: term.isEmpty
          ? 'deleted_at IS NULL'
          : 'deleted_at IS NULL AND '
                '(LOWER(name) LIKE ? OR phone LIKE ? OR LOWER(code) LIKE ?)',
      whereArgs: term.isEmpty ? null : ['%$term%', '%$term%', '%$term%'],
      orderBy: 'name COLLATE NOCASE',
      limit: 500,
    );
    final subs = <String, Map<String, dynamic>>{};
    for (final s in await deps.catalog.allSubscriptions()) {
      if (s['status'] == 'ATIVA') subs[s['clientId']?.toString() ?? ''] = s;
    }
    final list = [
      for (final r in rows)
        () {
          final c = Client.fromDbMap(r);
          final sub = subs[c.id];
          final type = r['customer_type'] as String?;
          return _ClientRow(c, type == 'SUBSCRITO' || sub != null, sub);
        }(),
    ];
    if (!mounted) return;
    setState(() {
      _rows = list;
      _page = 0;
    });
  }

  void _onSearch(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), _load);
  }

  static String address(Client c) {
    final building = c.building ?? '';
    final isBuilding =
        c.residenceType == ResidenceType.predio ||
        c.residenceType == ResidenceType.apartamento;
    if (isBuilding) {
      return 'Quadra ${c.block} · Prédio $building'
          '${(c.apartment ?? '').isEmpty ? '' : ', Ap. ${c.apartment}'}';
    }
    return 'Quadra ${c.block}${building.isEmpty ? '' : ' · Casa $building'}';
  }

  Future<void> _open(_ClientRow row) async {
    final deps = context.read<AppDependencies>();
    final deliveries = (await deps.deliveries.forClient(row.client.id))
      ..sort((a, b) => b.scheduledAt.compareTo(a.scheduledAt));
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) =>
          _ClientCard(row: row, deliveries: deliveries.take(5).toList()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final all = _rows;
    final rows = all
        ?.where(
          (r) => switch (_type) {
            'SUBSCRITO' => r.subscribed,
            'ANONIMO' => const {
              'ANONIMO',
              'INDEPENDENTE',
            }.contains(r.client.customerType),
            _ => true,
          },
        )
        .toList();
    final pages = rows == null ? 0 : (rows.length / _pageSize).ceil();
    final page = rows?.skip(_page * _pageSize).take(_pageSize).toList();

    return ListView(
      padding: const EdgeInsets.all(JolajuSpacing.x6),
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _search,
                onChanged: _onSearch,
                decoration: const InputDecoration(
                  hintText: 'Pesquisar por nome, telefone ou código',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            ),
            const SizedBox(width: JolajuSpacing.x3),
            SizedBox(
              width: 420,
              child: _FieldToggle<String?>(
                value: _type,
                onChanged: (v) => setState(() {
                  _type = v;
                  _page = 0;
                }),
                options: const [
                  (null, Icons.groups_outlined, 'Todos'),
                  ('SUBSCRITO', Icons.event_repeat, 'Subscritos'),
                  ('ANONIMO', Icons.water_drop_outlined, 'Anônimos'),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: JolajuSpacing.x4),
        if (rows == null)
          const Center(child: CircularProgressIndicator())
        else if (rows.isEmpty)
          const EmptyState(
            icon: Icons.groups_outlined,
            title: 'Sem clientes',
            message: 'Os clientes registados aparecem aqui.',
          )
        else ...[
          Text(
            '${rows.length} ${rows.length == 1 ? 'cliente' : 'clientes'}',
            style: theme.textTheme.titleSmall?.copyWith(
              color: tokens.textMuted,
            ),
          ),
          const SizedBox(height: JolajuSpacing.x2),
          for (final r in page!)
            Container(
              margin: const EdgeInsets.only(bottom: JolajuSpacing.x2),
              decoration: BoxDecoration(
                borderRadius: JolajuRadius.allMd,
                border: Border.all(color: tokens.borderSubtle),
              ),
              child: ListTile(
                tileColor: theme.colorScheme.surface,
                shape: RoundedRectangleBorder(borderRadius: JolajuRadius.allMd),
                onTap: () => _open(r),
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Text(
                    r.client.name.isEmpty
                        ? '?'
                        : r.client.name[0].toUpperCase(),
                    style: TextStyle(color: theme.colorScheme.primary),
                  ),
                ),
                title: Text(r.client.name),
                subtitle: Text(
                  [
                    r.client.phone,
                    address(r.client),
                    if (r.subscription != null)
                      '${r.subscription!['planName'] ?? 'Plano'}'
                          '${r.subscription!['nextDelivery'] == null ? '' : ' · próxima ${Formats.date(DateTime.tryParse('${r.subscription!['nextDelivery']}'))}'}',
                  ].join(' · '),
                ),
                trailing: StatusChip(
                  label: r.subscribed ? 'Subscrito' : 'Anônimo',
                  tone: r.subscribed ? SemanticTone.info : SemanticTone.neutral,
                  icon: r.subscribed
                      ? Icons.event_repeat
                      : Icons.water_drop_outlined,
                ),
              ),
            ),
          if (pages > 1) ...[
            const SizedBox(height: JolajuSpacing.x3),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _page > 0 ? () => setState(() => _page--) : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                  label: const Text('Anterior'),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: JolajuSpacing.x4,
                  ),
                  child: Text('Página ${_page + 1} de $pages'),
                ),
                OutlinedButton.icon(
                  onPressed: _page + 1 < pages
                      ? () => setState(() => _page++)
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                  label: const Text('Seguinte'),
                ),
              ],
            ),
          ],
        ],
      ],
    );
  }
}

/// Ficha do cliente (só consulta).
class _ClientCard extends StatelessWidget {
  const _ClientCard({required this.row, required this.deliveries});

  final _ClientRow row;
  final List<Delivery> deliveries;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final c = row.client;
    final sub = row.subscription;

    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: JolajuSpacing.x2),
      child: Row(
        children: [
          Icon(icon, size: 18, color: tokens.textMuted),
          const SizedBox(width: JolajuSpacing.x3),
          Expanded(child: Text(text)),
        ],
      ),
    );

    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(
        top: JolajuSpacing.x4,
        bottom: JolajuSpacing.x2,
      ),
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    return AlertDialog(
      title: Row(
        children: [
          Expanded(child: Text(c.name)),
          StatusChip(
            label: row.subscribed ? 'Subscrito' : 'Anônimo',
            tone: row.subscribed ? SemanticTone.info : SemanticTone.neutral,
          ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              line(Icons.badge_outlined, c.code),
              line(Icons.phone_outlined, c.phone),
              line(Icons.place_outlined, _ClientsViewState.address(c)),
              if (sub != null) ...[
                title('Subscrição'),
                line(Icons.event_repeat, '${sub['planName'] ?? 'Plano'}'),
                line(
                  Icons.water_drop_outlined,
                  '${sub['doneInCycle'] ?? 0} de ${sub['deliveriesInCycle'] ?? 0} '
                  'entregas feitas neste ciclo',
                ),
                if (sub['nextDelivery'] != null)
                  line(
                    Icons.event_outlined,
                    'Próxima: ${Formats.date(DateTime.tryParse('${sub['nextDelivery']}'))}',
                  ),
              ],
              title('Últimas entregas'),
              if (deliveries.isEmpty)
                Text(
                  'Ainda sem entregas.',
                  style: TextStyle(color: tokens.textMuted),
                )
              else
                for (final d in deliveries)
                  line(
                    Icons.local_shipping_outlined,
                    '${Formats.date(d.scheduledAt)} · ${d.status.label}'
                    '${d.courierName.isEmpty ? '' : ' · ${d.courierName}'}',
                  ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
    );
  }
}

/// Tipos de venda do operador, pela descrição gravada em cada movimento.
enum _SaleKind {
  quick('Venda rápida', 'Venda rápida · ', Icons.water_drop_outlined),
  subscription('Subscrições', 'Subscrição · ', Icons.event_repeat),
  kit('Kits', 'Kit galão + dispensador · ', Icons.inventory_2_outlined);

  const _SaleKind(this.label, this.prefix, this.icon);
  final String label;
  final String prefix;
  final IconData icon;

  static _SaleKind? of(String description) {
    for (final k in values) {
      if (description.startsWith(k.prefix)) return k;
    }
    return null;
  }
}

class _Sale {
  const _Sale(this.kind, this.at, this.description, this.amount, this.method);
  final _SaleKind kind;
  final DateTime at;
  final String description;
  final double amount;
  final String method;
}

/// Vendas de hoje (operador): total do dia, resumo por tipo e lista
/// paginada de 7 em 7, só de consulta. Da base deste computador.
class _TodaySalesView extends StatefulWidget {
  const _TodaySalesView();

  @override
  State<_TodaySalesView> createState() => _TodaySalesViewState();
}

class _TodaySalesViewState extends State<_TodaySalesView> {
  static const _pageSize = 10;
  List<_Sale>? _sales;
  _SaleKind? _filter;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = context.read<AppDependencies>().database.db;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).toUtc();
    final rows = await db.query(
      'finance_movements',
      columns: ['occurred_at', 'description', 'amount', 'payment_method'],
      where: "movement_type = 'ENTRADA' AND occurred_at >= ?",
      whereArgs: [start.toIso8601String()],
      orderBy: 'occurred_at DESC',
    );
    final sales = <_Sale>[];
    for (final r in rows) {
      final description = r['description'] as String? ?? '';
      final kind = _SaleKind.of(description);
      if (kind == null) continue;
      sales.add(
        _Sale(
          kind,
          DateTime.tryParse(r['occurred_at'] as String? ?? '')?.toLocal() ??
              now,
          description,
          (r['amount'] as num?)?.toDouble() ?? 0,
          PaymentMethod.fromCode(r['payment_method'] as String?).label,
        ),
      );
    }
    if (mounted) setState(() => _sales = sales);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final sales = _sales;
    if (sales == null) return const Center(child: CircularProgressIndicator());

    final total = sales.fold<double>(0, (t, s) => t + s.amount);
    final bottles = <String, int>{};
    for (final s in sales.where((s) => s.kind == _SaleKind.quick)) {
      final (label, qty) = QuickSales.parse(s.description);
      bottles[label] = (bottles[label] ?? 0) + qty;
    }
    final shown = _filter == null
        ? sales
        : sales.where((s) => s.kind == _filter).toList();
    final pages = (shown.length / _pageSize).ceil();

    Widget summary(_SaleKind k) {
      final items = sales.where((s) => s.kind == k).toList();
      final sum = items.fold<double>(0, (t, s) => t + s.amount);
      final detail = k == _SaleKind.quick && bottles.isNotEmpty
          ? [
              for (final p in QuickProduct.all)
                if ((bottles[p.label] ?? 0) > 0)
                  '${bottles[p.label]} × ${p.label}',
            ].join(' · ')
          : '${items.length} ${items.length == 1 ? 'venda' : 'vendas'}';
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(JolajuSpacing.x4),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: JolajuRadius.allMd,
            border: Border.all(color: tokens.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(k.icon, size: 18, color: theme.colorScheme.primary),
                  const SizedBox(width: JolajuSpacing.x2),
                  Text(k.label, style: theme.textTheme.titleSmall),
                ],
              ),
              const SizedBox(height: JolajuSpacing.x2),
              Text(
                Formats.money(sum),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: tokens.textStrong,
                ),
              ),
              Text(
                detail,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: tokens.textMuted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(JolajuSpacing.x6),
        children: [
          Text(
            'Total de hoje',
            style: theme.textTheme.labelLarge?.copyWith(
              color: tokens.textMuted,
            ),
          ),
          Text(
            Formats.money(total),
            style: theme.textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: tokens.textStrong,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            '${sales.length} ${sales.length == 1 ? 'venda' : 'vendas'}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: tokens.textMuted,
            ),
          ),
          const SizedBox(height: JolajuSpacing.x5),
          Row(
            children: [
              summary(_SaleKind.quick),
              const SizedBox(width: JolajuSpacing.x3),
              summary(_SaleKind.subscription),
              const SizedBox(width: JolajuSpacing.x3),
              summary(_SaleKind.kit),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x5),
          SizedBox(
            width: 620,
            child: _FieldToggle<_SaleKind?>(
              value: _filter,
              onChanged: (v) => setState(() {
                _filter = v;
                _page = 0;
              }),
              options: const [
                (null, Icons.receipt_long_outlined, 'Todas'),
                (_SaleKind.quick, Icons.water_drop_outlined, 'Venda rápida'),
                (_SaleKind.subscription, Icons.event_repeat, 'Subscrições'),
                (_SaleKind.kit, Icons.inventory_2_outlined, 'Kits'),
              ],
            ),
          ),
          const SizedBox(height: JolajuSpacing.x3),
          if (shown.isEmpty)
            const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Ainda sem vendas hoje',
              message: 'As vendas confirmadas hoje aparecem aqui.',
            )
          else ...[
            for (final s in shown.skip(_page * _pageSize).take(_pageSize))
              Container(
                margin: const EdgeInsets.only(bottom: JolajuSpacing.x2),
                decoration: BoxDecoration(
                  borderRadius: JolajuRadius.allMd,
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: ListTile(
                  tileColor: theme.colorScheme.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: JolajuRadius.allMd,
                  ),
                  leading: Text(
                    Formats.time(s.at),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  title: Text(s.description.substring(s.kind.prefix.length)),
                  subtitle: Text('${s.kind.label} · ${s.method}'),
                  trailing: Text(
                    Formats.money(s.amount),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: tokens.success,
                    ),
                  ),
                ),
              ),
            if (pages > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _page > 0 ? () => setState(() => _page--) : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                    label: const Text('Anterior'),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: JolajuSpacing.x4,
                    ),
                    child: Text('Página ${_page + 1} de $pages'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _page + 1 < pages
                        ? () => setState(() => _page++)
                        : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                    label: const Text('Seguinte'),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
