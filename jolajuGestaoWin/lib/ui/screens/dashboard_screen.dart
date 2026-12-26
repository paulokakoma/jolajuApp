import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/state/local_data_revision.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/delivery.dart';
import '../../data/models/finance.dart';
import '../../data/repositories/dashboard_repository.dart';
import '../../data/sync/sync_service.dart';
import '../shell/app_shell.dart';
import '../widgets/empty_state.dart';
import '../widgets/status_chip.dart';
import '../widgets/skeleton.dart';
import 'clients_screen.dart';
import 'finance_screen.dart';
import 'orders_screen.dart';

/// Painel da gestão. Cada bloco responde a uma pergunta e cada número
/// aparece uma só vez:
/// - O que falta fazer hoje? (indicadores e entregas de hoje)
/// - Quanto ganhámos e gastámos? (cartões do período e gráfico)
/// - Como correu a operação e onde está o dinheiro? (faixa de resumo)
/// - O que temos de pagar e para onde vai o dinheiro? (contas e categorias)
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.onNavigate,
    required this.onDataChanged,
  });

  final ValueChanged<GestaoSection> onNavigate;
  final VoidCallback onDataChanged;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late Future<DashboardData> _future;
  late Future<FinancePeriodData> _periodFuture;
  FinancePeriod _period = FinancePeriod.mes;
  DateTime? _seenSyncAt;
  int _seenLocalRevision = 0;

  // Últimos dados mostrados: ao atualizar, ficam no ecrã (sem voltar ao
  // esqueleto) até chegarem os novos.
  DashboardData? _lastData;
  FinancePeriodData? _lastPeriod;

  DashboardRepository get _repo => context.read<AppDependencies>().dashboard;

  @override
  void initState() {
    super.initState();
    _seenSyncAt = context.read<SyncController>().lastSyncedAt;
    _seenLocalRevision = context.read<LocalDataRevision>().value;
    _future = _repo.load();
    _periodFuture = _repo.financePeriod(_period);
  }

  void _reload() => setState(() {
    _future = _repo.load();
    _periodFuture = _repo.financePeriod(_period);
  });

  void _selectPeriod(FinancePeriod period) => setState(() {
    _period = period;
    _periodFuture = _repo.financePeriod(period);
  });

  Future<void> _afterChange(String message) async {
    widget.onDataChanged();
    await context.read<AppDependencies>().sync.refreshCounts();
    if (!mounted) return;
    _reload();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _newOrder() async {
    final order = await showCreateOrderDialog(context);
    if (order == null || !mounted) return;
    await _afterChange(
      'Encomenda ${order.code} criada com a entrega associada.',
    );
  }

  Future<void> _newMovement() async {
    if (!await showAddMovementDialog(context) || !mounted) return;
    await _afterChange('Movimento registado.');
  }

  Future<void> _newClient() async {
    final client = await showCreateClientDialog(context);
    if (client == null || !mounted) return;
    await _afterChange('${client.name} registado.');
  }

  Future<void> _pay(Payable payable) async {
    if (!await showPayPayableDialog(context, payable) || !mounted) return;
    await _afterChange('Pagamento de ${payable.name} registado como saída.');
  }

  @override
  Widget build(BuildContext context) {
    final syncedAt = context.select<SyncController, DateTime?>(
      (s) => s.lastSyncedAt,
    );
    final localRevision = context.watch<LocalDataRevision>().value;
    if (syncedAt != _seenSyncAt || localRevision != _seenLocalRevision) {
      _seenSyncAt = syncedAt;
      _seenLocalRevision = localRevision;
      // Tanto uma alteração local como uma vindas do servidor recarregam o
      // painel a partir da base local — não é preciso sincronizar à mão.
      _future = _repo.load();
      _periodFuture = _repo.financePeriod(_period);
    }

    return FutureBuilder<DashboardData>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasError && !snapshot.hasData) {
          return EmptyState(
            icon: Icons.error_outline,
            title: 'Não foi possível carregar o painel',
            message: snapshot.error.toString(),
            actionLabel: 'Tentar novamente',
            onAction: _reload,
          );
        }
        if (snapshot.data != null) _lastData = snapshot.data;
        final data = snapshot.data ?? _lastData;
        void go(GestaoSection s) => widget.onNavigate(s);

        return AnimatedSwitcher(
          duration: _Motion.of(context, _Motion.base),
          child: data == null
              ? const _Skeleton(key: ValueKey('skeleton'))
              : FutureBuilder<FinancePeriodData>(
                  key: const ValueKey('content'),
                  future: _periodFuture,
                  builder: (context, period) {
                    if (period.data != null) _lastPeriod = period.data;
                    final p = period.data ?? _lastPeriod;
                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(JolajuSpacing.x6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Reveal(
                            index: 0,
                            child: _Header(
                              onNewOrder: _newOrder,
                              onNewMovement: _newMovement,
                              onNewClient: _newClient,
                            ),
                          ),
                          const SizedBox(height: _gap),
                          _Reveal(
                            index: 1,
                            child: _BalanceCard(data: data, period: p),
                          ),
                          const SizedBox(height: _gap),
                          _Reveal(
                            index: 1,
                            child: _KpiRow(data: data, onNavigate: go),
                          ),
                          const SizedBox(height: _gap),
                          _Reveal(
                            index: 2,
                            child: _Split(
                              breakpoint: _splitBreakpoint,
                              leftFlex: 3,
                              rightFlex: 9,
                              left: _PeriodCards(data: p),
                              stackedLeftHeight: 360,
                              right: _FlowChartCard(
                                data: p,
                                period: _period,
                                onPeriodChanged: _selectPeriod,
                              ),
                            ),
                          ),
                          const SizedBox(height: _gap),
                          _Reveal(
                            index: 3,
                            child: _SummaryBand(data: data, period: p),
                          ),
                          const SizedBox(height: _gap),
                          _Reveal(
                            index: 4,
                            child: _Split(
                              breakpoint: _splitBreakpoint,
                              leftFlex: 6,
                              rightFlex: 6,
                              left: _PayablesCard(
                                data: data,
                                onPay: _pay,
                                onOpen: () => go(GestaoSection.finance),
                              ),
                              right: _CategoryCard(data: p),
                            ),
                          ),
                          const SizedBox(height: _gap),
                          _Reveal(
                            index: 5,
                            child: _Split(
                              breakpoint: _splitBreakpoint,
                              leftFlex: 6,
                              rightFlex: 6,
                              left: _TodayDeliveries(
                                data: data,
                                onOpen: () => go(GestaoSection.deliveries),
                              ),
                              right: _RecentMovements(
                                movements: data.recentMovements,
                                onOpen: () => go(GestaoSection.finance),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}

// ================================================================== Movimento

/// Tokens de movimento: nenhuma duração solta no ecrã.
abstract final class _Motion {
  static const Duration quick = Duration(milliseconds: 160);
  static const Duration base = Duration(milliseconds: 260);
  static const Duration count = Duration(milliseconds: 700);
  static const Duration stagger = Duration(milliseconds: 60);
  static const Curve easeOut = Curves.easeOutCubic;

  /// "Reduzir movimento" do sistema anula as animações.
  static Duration of(BuildContext context, Duration value) =>
      MediaQuery.maybeDisableAnimationsOf(context) == true
      ? Duration.zero
      : value;
}

/// Entrada suave (sobe e aparece), escalonada por [index].
class _Reveal extends StatelessWidget {
  const _Reveal({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final duration = _Motion.of(
      context,
      _Motion.base + _Motion.stagger * index,
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Interval(
        duration == Duration.zero ? 0 : (index * 0.12).clamp(0, 0.6),
        1,
        curve: _Motion.easeOut,
      ),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Número que conta até ao valor (e volta a contar quando muda).
class _CountUp extends StatelessWidget {
  const _CountUp({required this.value, required this.format, this.style});

  final double value;
  final String Function(double) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value),
      duration: _Motion.of(context, _Motion.count),
      curve: _Motion.easeOut,
      builder: (context, v, _) => Text(
        format(v),
        style: style?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton({super.key});

  @override
  Widget build(BuildContext context) {
    Widget block(double h) => SkeletonBox(height: h, radius: JolajuRadius.lg);
    return Skeleton(
      child: Padding(
        padding: const EdgeInsets.all(JolajuSpacing.x6),
        child: Column(
          children: [
            block(140),
            const SizedBox(height: _gap),
            Row(
              children: [
                for (var i = 0; i < 4; i++) ...[
                  if (i > 0) const SizedBox(width: _gap),
                  Expanded(child: block(88)),
                ],
              ],
            ),
            const SizedBox(height: _gap),
            // Ocupa o espaço que sobra (não transborda em janelas baixas).
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 3, child: block(double.infinity)),
                  const SizedBox(width: _gap),
                  Expanded(flex: 9, child: block(double.infinity)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================================================================== Cores

/// Séries (identidade, não estado): azul = ganhos, laranja = gastos.
/// Tons categóricos validados, com passos próprios para o modo escuro.
class _Series {
  const _Series(this.income, this.expense);

  final Color income;
  final Color expense;

  static _Series of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const _Series(Color(0xFF3987E5), Color(0xFFD95926))
      : const _Series(Color(0xFF2A78D6), Color(0xFFEB6834));
}

String _signed(double v) => '${v < 0 ? '−' : ''}${Formats.money(v.abs())}';

String _short(double v) {
  final a = v.abs();
  final sign = v < 0 ? '−' : '';
  if (a >= 1e6) return '$sign${(a / 1e6).toStringAsFixed(a >= 1e7 ? 0 : 1)} M';
  if (a >= 1e3) {
    return '$sign${(a / 1e3).toStringAsFixed(a >= 1e4 ? 0 : 1)} mil';
  }
  return '$sign${a.toStringAsFixed(0)}';
}

/// Espaço único entre blocos e entre cartões (horizontal e vertical), para
/// que todas as margens alinhem com a grelha de 4 colunas dos indicadores.
const double _gap = JolajuSpacing.x5;

/// Largura a partir da qual os cartões ficam lado a lado.
const double _splitBreakpoint = 1040;

double? _change(double now, double before) =>
    before == 0 ? null : (now - before) / before.abs() * 100;

// ================================================================== Blocos

class _Card extends StatelessWidget {
  const _Card({
    required this.child,
    this.title,
    this.trailing,
    this.padding = const EdgeInsets.all(JolajuSpacing.x5),
  });

  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: JolajuRadius.allLg,
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            // Altura fixa: os divisores de cartões lado a lado ficam alinhados,
            // seja qual for o conteúdo à direita (botão, texto ou pílulas).
            Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: JolajuSpacing.x5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title!,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: tokens.textStrong,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
            Divider(height: 1, color: tokens.borderSubtle),
          ],
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

class _Split extends StatelessWidget {
  const _Split({
    required this.left,
    required this.right,
    required this.breakpoint,
    this.leftFlex = 1,
    this.rightFlex = 1,
    this.stackedLeftHeight,
  });

  /// Altura do lado esquerdo quando fica empilhado (para conteúdo com
  /// Expanded, que numa coluna com scroll não tem altura).
  final double? stackedLeftHeight;
  final Widget left;
  final Widget right;
  final double breakpoint;
  final int leftFlex;
  final int rightFlex;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < breakpoint) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (stackedLeftHeight == null)
                left
              else
                SizedBox(height: stackedLeftHeight, child: left),
              const SizedBox(height: _gap),
              right,
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: leftFlex, child: left),
              const SizedBox(width: _gap),
              Expanded(flex: rightFlex, child: right),
            ],
          ),
        );
      },
    );
  }
}

/// Linhas de uma lista de cartão, separadas por divisores finos. As três
/// listas do painel (contas, entregas, movimentos) usam o mesmo ritmo.
class _RowList extends StatelessWidget {
  const _RowList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final divider = JolajuTokens.of(context).borderSubtle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Divider(height: 1, color: divider),
          children[i],
        ],
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x6),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: JolajuTokens.of(context).textMuted),
      ),
    );
  }
}

// ================================================================= Cabeçalho

class _Header extends StatelessWidget {
  const _Header({
    required this.onNewOrder,
    required this.onNewMovement,
    required this.onNewClient,
  });

  final VoidCallback onNewOrder;
  final VoidCallback onNewMovement;
  final VoidCallback onNewClient;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final date = DateFormat(
      "EEEE, d 'de' MMMM",
      'pt_PT',
    ).format(Formats.nowLuanda());
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: JolajuSpacing.x4,
      runSpacing: JolajuSpacing.x3,
      children: [
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Visão geral',
              style: theme.textTheme.headlineSmall?.copyWith(
                color: tokens.textStrong,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              date[0].toUpperCase() + date.substring(1),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: tokens.textMuted,
              ),
            ),
          ],
        ),
        Wrap(
          spacing: JolajuSpacing.x2,
          runSpacing: JolajuSpacing.x2,
          children: [
            OutlinedButton.icon(
              onPressed: onNewClient,
              icon: const Icon(Icons.person_add_alt_outlined, size: 18),
              label: const Text('Cliente'),
            ),
            OutlinedButton.icon(
              onPressed: onNewMovement,
              icon: const Icon(Icons.swap_vert_rounded, size: 18),
              label: const Text('Entrada / saída'),
            ),
            FilledButton.icon(
              onPressed: onNewOrder,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Nova encomenda'),
            ),
          ],
        ),
      ],
    );
  }
}

// ======================================================= Indicadores (KPIs)

class _KpiRow extends StatelessWidget {
  const _KpiRow({required this.data, required this.onNavigate});

  final DashboardData data;
  final ValueChanged<GestaoSection> onNavigate;

  @override
  Widget build(BuildContext context) {
    final toDo = data.todayDeliveries
        .where(
          (d) =>
              d.status == DeliveryStatus.agendada ||
              d.status == DeliveryStatus.emRota ||
              d.status == DeliveryStatus.remarcada,
        )
        .length;
    final now = DateTime.now();
    final expired = data.todayDeliveries
        .where((d) => d.deadlineAt(now) == DeliveryDeadline.expired)
        .length;
    final expiring = data.todayDeliveries
        .where((d) => d.deadlineAt(now) == DeliveryDeadline.expiring)
        .length;
    final tiles = [
      _Kpi(
        value: toDo.toDouble(),
        label: [
          'Entregas por fazer',
          if (expired > 0) '$expired expirada(s)',
          if (expiring > 0) '$expiring a expirar',
        ].join(' · '),
        icon: Icons.local_shipping_rounded,
        color: const Color(0xFF1E8E5A),
        onTap: () => onNavigate(GestaoSection.deliveries),
      ),
      _Kpi(
        value: data.openOrders.toDouble(),
        label: 'Encomendas em aberto',
        icon: Icons.receipt_long_rounded,
        color: const Color(0xFFF59E0B),
        onTap: () => onNavigate(GestaoSection.orders),
      ),
      _Kpi(
        value: data.warehouse.full.toDouble(),
        label: 'Garrafões cheios em armazém',
        icon: Icons.water_drop_rounded,
        color: const Color(0xFFEF6461),
        onTap: () => onNavigate(GestaoSection.bottles),
      ),
      _Kpi(
        value: data.activeClients.toDouble(),
        label: 'Clientes ativos',
        icon: Icons.groups_rounded,
        color: const Color(0xFF1565F5),
        onTap: () => onNavigate(GestaoSection.clients),
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 760 ? 4 : 2;
        final width = (constraints.maxWidth - _gap * (columns - 1)) / columns;
        return Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: [for (final t in tiles) SizedBox(width: width, child: t)],
        );
      },
    );
  }
}

class _Kpi extends StatefulWidget {
  const _Kpi({
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final double value;
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  State<_Kpi> createState() => _KpiState();
}

class _KpiState extends State<_Kpi> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: _Motion.of(context, _Motion.quick),
          curve: _Motion.easeOut,
          transform: Matrix4.translationValues(0, _hover ? -2 : 0, 0),
          padding: const EdgeInsets.symmetric(
            horizontal: JolajuSpacing.x5,
            vertical: JolajuSpacing.x4,
          ),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: JolajuRadius.allLg,
            border: Border.all(
              color: _hover
                  ? widget.color.withValues(alpha: 0.4)
                  : tokens.borderSubtle,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _CountUp(
                      value: widget.value,
                      format: (v) => v.round().toString(),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: tokens.textStrong,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: tokens.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: JolajuSpacing.x3),
              AnimatedScale(
                scale: _hover ? 1.08 : 1,
                duration: _Motion.of(context, _Motion.quick),
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: widget.color,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(widget.icon, color: Colors.white, size: 24),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================ Resumo do saldo

/// Cartão de largura total no topo: o saldo acumulado e, ao lado, as
/// entradas e saídas do período e o que há a pagar nos próximos 30 dias.
class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.data, required this.period});

  final DashboardData data;

  /// Não usado: o saldo é sempre do mês corrente.
  final FinancePeriodData? period;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final series = _Series.of(context);
    final month = DateFormat('MMMM', 'pt_PT').format(Formats.nowLuanda());
    final available = data.monthAvailable;

    Widget figure(String label, double value, Color? color, String sign) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(height: JolajuSpacing.x1),
            _CountUp(
              value: value,
              format: (v) => '$sign${Formats.compactMoney(v)}',
              style: theme.textTheme.titleLarge?.copyWith(
                color: color ?? tokens.textStrong,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        );

    final lead = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Saldo de $month',
          style: theme.textTheme.titleMedium?.copyWith(
            color: tokens.textMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: JolajuSpacing.x1),
        _CountUp(
          value: available,
          format: (v) => Formats.money(v),
          style: theme.textTheme.displaySmall?.copyWith(
            color: available < 0 ? tokens.danger : tokens.textStrong,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: JolajuSpacing.x1),
        Text(
          'O que resta: entradas menos gastos menos contas a pagar do mês',
          style: theme.textTheme.bodySmall?.copyWith(color: tokens.textMuted),
        ),
      ],
    );

    final figures = [
      figure('Entradas do mês', data.monthIncome, series.income, ''),
      figure('Gastos do mês', data.monthExpense, series.expense, '−'),
      figure(
        'Contas a pagar do mês',
        data.monthPayablesOpen,
        data.monthPayablesOpen > 0 ? tokens.danger : null,
        '−',
      ),
    ];

    return _Card(
      padding: const EdgeInsets.all(JolajuSpacing.x6),
      child: LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth < 760) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                lead,
                const SizedBox(height: JolajuSpacing.x5),
                Wrap(
                  spacing: JolajuSpacing.x8,
                  runSpacing: JolajuSpacing.x4,
                  children: figures,
                ),
              ],
            );
          }
          return Row(
            children: [
              Expanded(flex: 5, child: lead),
              for (final f in figures) ...[
                Container(
                  width: 1,
                  height: 56,
                  margin: const EdgeInsets.symmetric(
                    horizontal: JolajuSpacing.x5,
                  ),
                  color: tokens.borderSubtle,
                ),
                Expanded(flex: 3, child: f),
              ],
            ],
          );
        },
      ),
    );
  }
}

// ================================================= Cartões do período (esq.)

class _PeriodCards extends StatelessWidget {
  const _PeriodCards({required this.data});

  final FinancePeriodData? data;

  @override
  Widget build(BuildContext context) {
    final d = data;
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final series = _Series.of(context);
    final income = d?.income ?? 0;
    final expense = d?.expense ?? 0;
    final result = income - expense;
    final margin = income == 0 ? 0.0 : (result / income).clamp(0.0, 1.0);
    final periodName = switch (d?.period) {
      FinancePeriod.semana => 'nos últimos 7 dias',
      FinancePeriod.ano => 'este ano',
      _ => 'este mês',
    };

    return Column(
      children: [
        Expanded(
          child: _Card(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: _CountUp(
                          value: income,
                          format: (v) => Formats.money(v, withSymbol: false),
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: tokens.textStrong,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        'Ganhos $periodName (AOA)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                _TrendBox(
                  change: d == null ? null : _change(income, d.previousIncome),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: _gap),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(JolajuSpacing.x5),
            decoration: BoxDecoration(
              borderRadius: JolajuRadius.allLg,
              gradient: LinearGradient(
                colors: [
                  series.expense,
                  Color.lerp(series.expense, Colors.white, 0.18)!,
                ],
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: _CountUp(
                          value: expense,
                          format: (v) => Formats.money(v, withSymbol: false),
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        'Gastos $periodName (AOA)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 110,
                  height: 44,
                  child: CustomPaint(
                    painter: _SparkPainter(
                      values: [
                        for (final b in d?.buckets ?? const <FinanceBucket>[])
                          if (!b.isFuture) b.expense,
                      ],
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: _gap),
        Expanded(
          child: _Card(
            padding: EdgeInsets.zero,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Padding(
                  padding: const EdgeInsets.all(JolajuSpacing.x5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: _CountUp(
                                value: result,
                                format: (v) =>
                                    Formats.money(v, withSymbol: false),
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  color: result < 0
                                      ? tokens.danger
                                      : tokens.textStrong,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              income == 0
                                  ? 'Resultado $periodName'
                                  : 'Resultado · margem ${(result / income * 100).round()}%',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: tokens.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      _TrendBox(
                        change: d == null
                            ? null
                            : _change(result, d.previousResult),
                      ),
                    ],
                  ),
                ),
                // Fração dos ganhos que ficou como resultado.
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(JolajuRadius.lg),
                  ),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: margin),
                    duration: _Motion.of(context, _Motion.count),
                    curve: _Motion.easeOut,
                    builder: (context, v, _) => LinearProgressIndicator(
                      value: v,
                      minHeight: 6,
                      color: tokens.success,
                      backgroundColor: tokens.surfaceSunken,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Variação face ao período anterior (seta + percentagem).
class _TrendBox extends StatelessWidget {
  const _TrendBox({required this.change});

  final double? change;

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    final c = change;
    final up = (c ?? 0) >= 0;
    final (bg, fg) = c == null
        ? (tokens.surfaceSunken, tokens.textMuted)
        : up
        ? (tokens.successContainer, tokens.success)
        : (tokens.dangerContainer, tokens.danger);
    return Tooltip(
      message: c == null
          ? 'Sem período anterior para comparar'
          : 'Face ao período anterior',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: JolajuRadius.allMd,
          border: Border.all(color: fg.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              c == null
                  ? Icons.remove
                  : (up ? Icons.arrow_upward : Icons.arrow_downward),
              size: 16,
              color: fg,
            ),
            if (c != null) ...[
              const SizedBox(width: 4),
              Text(
                '${c.abs().toStringAsFixed(c.abs() < 10 ? 1 : 0)}%',
                style: TextStyle(
                  color: fg,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SparkPainter extends CustomPainter {
  _SparkPainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final top = values.fold<double>(0, math.max);
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height - (top == 0 ? 0 : values[i] / top) * size.height;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_SparkPainter old) =>
      old.values != values || old.color != color;
}

// ================================================== Gráfico de linhas (dir.)

class _FlowChartCard extends StatelessWidget {
  const _FlowChartCard({
    required this.data,
    required this.period,
    required this.onPeriodChanged,
  });

  final FinancePeriodData? data;
  final FinancePeriod period;
  final ValueChanged<FinancePeriod> onPeriodChanged;

  @override
  Widget build(BuildContext context) {
    final series = _Series.of(context);
    final tokens = JolajuTokens.of(context);
    final d = data;
    return _Card(
      title: 'Ganhos e gastos',
      trailing: _PeriodPills(value: period, onChanged: onPeriodChanged),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _Legend(color: series.income, label: 'Ganhos'),
              const SizedBox(width: JolajuSpacing.x4),
              _Legend(color: series.expense, label: 'Gastos'),
              const Spacer(),
              if (d != null && d.buckets.isNotEmpty)
                Text(
                  'Média diária de ganhos: ${Formats.compactMoney(_dailyAverage(d))}',
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: tokens.textMuted),
                ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x3),
          SizedBox(
            height: 280,
            child: d == null
                ? const Skeleton(child: SkeletonBox(height: 280))
                : _LineChart(data: d, series: series),
          ),
        ],
      ),
    );
  }

  /// Contexto para ler os picos: ganho médio por dia já decorrido.
  static double _dailyAverage(FinancePeriodData d) {
    final past = d.buckets.where((b) => !b.isFuture).toList();
    if (past.isEmpty) return 0;
    final days = d.period == FinancePeriod.ano
        ? past.length * 30.4
        : past.length.toDouble();
    return d.income / days;
  }
}

/// Seletor de período em pílulas, com indicador que desliza.
class _PeriodPills extends StatelessWidget {
  const _PeriodPills({required this.value, required this.onChanged});

  final FinancePeriod value;
  final ValueChanged<FinancePeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    const width = 72.0;
    final index = FinancePeriod.values.indexOf(value);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: tokens.surfaceSunken,
        borderRadius: JolajuRadius.allPill,
      ),
      child: SizedBox(
        width: width * FinancePeriod.values.length,
        height: 30,
        child: Stack(
          children: [
            AnimatedPositioned(
              duration: _Motion.of(context, _Motion.base),
              curve: _Motion.easeOut,
              left: index * width,
              top: 0,
              bottom: 0,
              width: width,
              child: Container(
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: JolajuRadius.allPill,
                ),
              ),
            ),
            Row(
              children: [
                for (final p in FinancePeriod.values)
                  SizedBox(
                    width: width,
                    child: InkWell(
                      borderRadius: JolajuRadius.allPill,
                      onTap: () => onChanged(p),
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: _Motion.of(context, _Motion.quick),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: p == value
                                ? scheme.onPrimary
                                : tokens.textMuted,
                          ),
                          child: Text(p.label),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: JolajuTokens.of(context).textBody),
        ),
      ],
    );
  }
}

/// Linhas suaves de ganhos e gastos com uma só escala, grelha discreta,
/// cursor vertical com tooltip ao passar o rato e desenho animado.
class _LineChart extends StatefulWidget {
  const _LineChart({required this.data, required this.series});

  final FinancePeriodData data;
  final _Series series;

  @override
  State<_LineChart> createState() => _LineChartState();
}

class _LineChartState extends State<_LineChart> {
  int? _hover;

  static const _left = 56.0;
  static const _bottom = 26.0;

  String _label(DateTime start) => switch (widget.data.period) {
    FinancePeriod.semana => DateFormat(
      'EEE d',
      'pt_PT',
    ).format(start).replaceAll('.', ''),
    FinancePeriod.mes => '${start.day}',
    FinancePeriod.ano => DateFormat(
      'MMM',
      'pt_PT',
    ).format(start).replaceAll('.', ''),
  };

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    final theme = Theme.of(context);
    final buckets = widget.data.buckets;
    if (buckets.isEmpty) return const _Empty('Sem dados para este período.');

    return LayoutBuilder(
      builder: (context, constraints) {
        final plotWidth = constraints.maxWidth - _left;
        final step = buckets.length == 1
            ? 0.0
            : plotWidth / (buckets.length - 1);
        final hover = _hover;
        final b = hover == null ? null : buckets[hover];

        return MouseRegion(
          onHover: (e) {
            final x = e.localPosition.dx - _left;
            if (x < -8 || step == 0) return;
            final i = (x / step).round().clamp(0, buckets.length - 1);
            if (i != _hover) setState(() => _hover = i);
          },
          onExit: (_) => setState(() => _hover = null),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: TweenAnimationBuilder<double>(
                  key: ValueKey(widget.data.period),
                  tween: Tween(begin: 0, end: 1),
                  duration: _Motion.of(context, _Motion.count),
                  curve: _Motion.easeOut,
                  builder: (context, t, _) => CustomPaint(
                    painter: _LinePainter(
                      data: widget.data,
                      series: widget.series,
                      grid: tokens.borderSubtle,
                      axis: tokens.borderDefault,
                      labelStyle: theme.textTheme.labelSmall!.copyWith(
                        color: tokens.textMuted,
                      ),
                      surface: theme.colorScheme.surface,
                      progress: t,
                      hover: hover,
                      labelFor: _label,
                      left: _left,
                      bottom: _bottom,
                    ),
                  ),
                ),
              ),
              if (b != null)
                Positioned(
                  left: (_left + hover! * step + 12).clamp(
                    0.0,
                    math.max(0.0, constraints.maxWidth - 190),
                  ),
                  top: 4,
                  child: IgnorePointer(
                    child: Container(
                      width: 178,
                      padding: const EdgeInsets.all(JolajuSpacing.x3),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: JolajuRadius.allMd,
                        border: Border.all(color: tokens.borderDefault),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.data.period == FinancePeriod.ano
                                ? Formats.month(b.start)
                                : DateFormat(
                                    'EEEE, d MMM',
                                    'pt_PT',
                                  ).format(b.start),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: tokens.textStrong,
                            ),
                          ),
                          const SizedBox(height: 6),
                          if (b.isFuture)
                            Text(
                              'Ainda por acontecer',
                              style: theme.textTheme.bodySmall,
                            )
                          else ...[
                            _TipRow(
                              color: widget.series.income,
                              label: 'Ganhos',
                              value: Formats.money(b.income),
                            ),
                            _TipRow(
                              color: widget.series.expense,
                              label: 'Gastos',
                              value: Formats.money(b.expense),
                            ),
                            const Divider(height: 10),
                            _TipRow(
                              label: 'Resultado',
                              value: _signed(b.income - b.expense),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _TipRow extends StatelessWidget {
  const _TipRow({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          if (color != null) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.textMuted,
              ),
            ),
          ),
          Text(
            value,
            style: theme.textTheme.labelMedium?.copyWith(
              color: tokens.textStrong,
            ),
          ),
        ],
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.data,
    required this.series,
    required this.grid,
    required this.axis,
    required this.labelStyle,
    required this.surface,
    required this.progress,
    required this.hover,
    required this.labelFor,
    required this.left,
    required this.bottom,
  });

  final FinancePeriodData data;
  final _Series series;
  final Color grid;
  final Color axis;
  final TextStyle labelStyle;
  final Color surface;
  final double progress;
  final int? hover;
  final String Function(DateTime) labelFor;
  final double left;
  final double bottom;

  static double _niceMax(double v) {
    if (v <= 0) return 1000;
    final e = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
    for (final s in [1.0, 2.0, 2.5, 5.0, 10.0]) {
      if (v <= s * e) return s * e;
    }
    return 10 * e;
  }

  void _text(
    Canvas canvas,
    String text,
    Offset at, {
    TextAlign align = TextAlign.left,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: labelStyle),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    final dx = switch (align) {
      TextAlign.right => at.dx - tp.width,
      TextAlign.center => at.dx - tp.width / 2,
      _ => at.dx,
    };
    tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final buckets = data.buckets;
    final plotW = size.width - left;
    final plotH = size.height - bottom;
    final top = _niceMax(
      buckets.fold<double>(
        0,
        (m, b) => math.max(m, math.max(b.income, b.expense)),
      ),
    );
    final step = buckets.length == 1 ? 0.0 : plotW / (buckets.length - 1);

    // Grelha horizontal (linhas finas e contínuas) e eixo de valores.
    const lines = 4;
    for (var i = 0; i <= lines; i++) {
      final y = plotH - plotH * i / lines;
      canvas.drawLine(
        Offset(left, y),
        Offset(size.width, y),
        Paint()
          ..color = i == 0 ? axis : grid
          ..strokeWidth = 1,
      );
      _text(
        canvas,
        _short(top * i / lines),
        Offset(left - 10, y),
        align: TextAlign.right,
      );
    }

    // Rótulos do eixo temporal, espaçados para não se sobreporem.
    final every = math.max(1, (buckets.length / (plotW / 48)).ceil());
    for (var i = 0; i < buckets.length; i += every) {
      _text(
        canvas,
        labelFor(buckets[i].start),
        Offset(left + i * step, plotH + bottom / 2 + 2),
        align: TextAlign.center,
      );
    }

    // Só se desenham os intervalos já decorridos.
    final firstFuture = buckets.indexWhere((b) => b.isFuture);
    final count = firstFuture == -1 ? buckets.length : firstFuture;
    if (count == 0) return;

    if (hover != null && hover! < buckets.length) {
      final x = left + hover! * step;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, plotH),
        Paint()
          ..color = axis
          ..strokeWidth = 1,
      );
    }

    Offset point(int i, double v) => Offset(
      left + i * step,
      plotH - (v / top).clamp(0.0, 1.0) * plotH * progress,
    );

    void drawSeries(double Function(FinanceBucket) value, Color color) {
      final pts = [for (var i = 0; i < count; i++) point(i, value(buckets[i]))];
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        final p0 = pts[i - 1];
        final p1 = pts[i];
        final mx = (p0.dx + p1.dx) / 2;
        path.cubicTo(mx, p0.dy, mx, p1.dy, p1.dx, p1.dy);
      }
      final area = Path.from(path)
        ..lineTo(pts.last.dx, plotH)
        ..lineTo(pts.first.dx, plotH)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0.16), color.withValues(alpha: 0)],
          ).createShader(Rect.fromLTWH(left, 0, plotW, plotH)),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      );
      // Marcadores quando há poucos pontos, ou no ponto sob o cursor.
      for (var i = 0; i < pts.length; i++) {
        if (pts.length <= 12 || i == hover) {
          canvas.drawCircle(
            pts[i],
            i == hover ? 6 : 4.5,
            Paint()..color = surface,
          );
          canvas.drawCircle(pts[i], i == hover ? 4 : 3, Paint()..color = color);
        }
      }
    }

    drawSeries((b) => b.expense, series.expense);
    drawSeries((b) => b.income, series.income);
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.data != data ||
      old.progress != progress ||
      old.hover != hover ||
      old.series != series ||
      old.surface != surface;
}

// =========================================================== Faixa de resumo

class _SummaryBand extends StatelessWidget {
  const _SummaryBand({required this.data, required this.period});

  final DashboardData data;
  final FinancePeriodData? period;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Entregas de hoje por hora agendada (7h–20h).
    final perHour = List<double>.filled(14, 0);
    for (final d in data.todayDeliveries) {
      final h = Formats.toLuanda(d.scheduledAt).hour - 7;
      if (h >= 0 && h < perHour.length) perHour[h] += 1;
    }
    final rate = data.deliveriesToday == 0
        ? null
        : data.deliveriesDone / data.deliveriesToday * 100;
    return Container(
      padding: const EdgeInsets.all(JolajuSpacing.x6),
      decoration: BoxDecoration(
        borderRadius: JolajuRadius.allLg,
        gradient: LinearGradient(
          colors: dark
              ? const [Color(0xFF0B3A8C), Color(0xFF14509E)]
              : const [Color(0xFF1565F5), Color(0xFF2B8CFF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Builder(
        builder: (context) {
          final left = _BandHalf(
            title: 'Operação de hoje',
            icon: Icons.emoji_events_rounded,
            value: data.deliveriesDone.toDouble(),
            format: (v) => '${v.round()} / ${data.deliveriesToday}',
            caption: 'Entregas concluídas',
            detail: rate == null
                ? 'Sem entregas agendadas'
                : '${rate.round()}% de sucesso · ${data.deliveriesFailed} falhada(s)',
            bars: perHour,
            barsHint: 'Entregas agendadas por hora (7h–20h)',
          );
          // O saldo está no cartão do topo; a faixa mostra só a operação.
          return left;
        },
      ),
    );
  }
}

class _BandHalf extends StatelessWidget {
  const _BandHalf({
    required this.title,
    required this.icon,
    required this.value,
    required this.format,
    required this.caption,
    required this.detail,
    required this.bars,
    required this.barsHint,
  });

  final String title;
  final IconData icon;
  final double value;
  final String Function(double) format;
  final String caption;
  final String detail;
  final List<double> bars;
  final String barsHint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final soft = Colors.white.withValues(alpha: 0.75);
    final shown = bars.length > 16 ? bars.sublist(bars.length - 16) : bars;
    final top = shown.fold<double>(0, math.max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: JolajuSpacing.x5),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white),
            ),
            const SizedBox(width: JolajuSpacing.x4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CountUp(
                    value: value,
                    format: format,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    caption,
                    style: theme.textTheme.bodySmall?.copyWith(color: soft),
                  ),
                  const SizedBox(height: JolajuSpacing.x2),
                  Text(
                    detail,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: JolajuSpacing.x4),
            Tooltip(
              message: barsHint,
              child: SizedBox(
                width: 150,
                height: 72,
                child: top == 0
                    ? Align(
                        alignment: Alignment.bottomRight,
                        child: Text('—', style: TextStyle(color: soft)),
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (final v in shown)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(begin: 0, end: v / top),
                                  duration: _Motion.of(context, _Motion.count),
                                  curve: _Motion.easeOut,
                                  builder: (context, f, _) => Container(
                                    height: v == 0 ? 2 : math.max(3, 72 * f),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: v == 0 ? 0.3 : 0.92,
                                      ),
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(2),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ============================================================ Contas a pagar

class _PayablesCard extends StatelessWidget {
  const _PayablesCard({
    required this.data,
    required this.onPay,
    required this.onOpen,
  });

  final DashboardData data;
  final ValueChanged<Payable> onPay;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    final rows = data.openPayables.take(5).toList();
    final more = data.openPayables.length - rows.length;
    return _Card(
      title: 'Contas a pagar',
      trailing: TextButton(
        onPressed: onOpen,
        child: Text(more > 0 ? 'Ver todas (+$more)' : 'Gerir contas'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _Mini(label: 'Em aberto', value: data.payablesOpenTotal),
              _Mini(
                label: data.overduePayables == 1
                    ? '1 vencida'
                    : '${data.overduePayables} vencidas',
                value: data.overdueTotal,
                color: data.overduePayables > 0 ? tokens.danger : null,
                icon: data.overduePayables > 0
                    ? Icons.warning_amber_rounded
                    : null,
              ),
              _Mini(label: 'Próximos 7 dias', value: data.dueNext7Days),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x3),
          Divider(height: 1, color: tokens.borderSubtle),
          if (rows.isEmpty)
            const _Empty('Não há contas a pagar em aberto.')
          else
            _RowList(
              children: [
                for (final p in rows)
                  _PayableRow(payable: p, onPay: () => onPay(p)),
              ],
            ),
        ],
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini({
    required this.label,
    required this.value,
    this.color,
    this.icon,
  });

  final String label;
  final double value;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: color ?? tokens.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          _CountUp(
            value: value,
            format: Formats.compactMoney,
            style: theme.textTheme.titleMedium?.copyWith(
              color: tokens.textStrong,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _PayableRow extends StatelessWidget {
  const _PayableRow({required this.payable, required this.onPay});

  final Payable payable;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final status = payable.effectiveStatus;
    final (tone, icon) = switch (status) {
      PayableStatus.vencida => (
        SemanticTone.danger,
        Icons.warning_amber_rounded,
      ),
      PayableStatus.aVencer => (
        SemanticTone.warning,
        Icons.notifications_active_outlined,
      ),
      _ => (SemanticTone.neutral, Icons.event_note_outlined),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x3),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  payable.name,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: tokens.textStrong,
                  ),
                ),
                Text(
                  '${payable.payee} · vence ${Formats.date(payable.dueDate)}',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ],
            ),
          ),
          StatusChip(label: status.label, tone: tone, icon: icon),
          const SizedBox(width: JolajuSpacing.x3),
          Text(
            Formats.money(payable.outstanding),
            style: theme.textTheme.labelLarge?.copyWith(
              color: tokens.textStrong,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: JolajuSpacing.x2),
          FilledButton.tonal(onPressed: onPay, child: const Text('Pagar')),
        ],
      ),
    );
  }
}

// ====================================================== Gastos por categoria

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.data});

  final FinancePeriodData? data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final expenseColor = _Series.of(context).expense;
    final shares = data?.expensesByCategory ?? const <CategoryShare>[];
    final total = shares.fold<double>(0, (s, c) => s + c.amount);
    final rows = shares.take(5).toList();
    final others = shares.skip(5).fold<double>(0, (s, c) => s + c.amount);
    if (others > 0) rows.add(CategoryShare(category: 'Outras', amount: others));
    final periodName = switch (data?.period) {
      FinancePeriod.semana => 'Últimos 7 dias',
      FinancePeriod.ano => 'Este ano',
      _ => 'Este mês',
    };

    return _Card(
      title: 'Para onde vai o dinheiro',
      trailing: Text(
        periodName,
        style: theme.textTheme.labelSmall?.copyWith(color: tokens.textMuted),
      ),
      child: rows.isEmpty
          ? const _Empty('Sem gastos neste período.')
          : Column(
              children: [
                for (final row in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: JolajuSpacing.x2,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                row.category,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: tokens.textStrong,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              '${Formats.money(row.amount)} · ${(row.amount / total * 100).round()}%',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: tokens.textMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: JolajuRadius.allPill,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(begin: 0, end: row.amount / total),
                            duration: _Motion.of(context, _Motion.count),
                            curve: _Motion.easeOut,
                            // Uma só série (gastos): magnitude num tom único.
                            builder: (context, v, _) => LinearProgressIndicator(
                              value: v,
                              minHeight: 10,
                              color: expenseColor,
                              backgroundColor: tokens.surfaceSunken,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

// ========================================================== Entregas de hoje

class _TodayDeliveries extends StatelessWidget {
  const _TodayDeliveries({required this.data, required this.onOpen});

  final DashboardData data;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final rows = data.todayDeliveries.take(6).toList();
    final more = data.todayDeliveries.length - rows.length;
    return _Card(
      title: 'Entregas de hoje',
      trailing: TextButton(
        onPressed: onOpen,
        child: Text(more > 0 ? 'Ver todas (+$more)' : 'Ver todas'),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: JolajuSpacing.x5,
        vertical: JolajuSpacing.x2,
      ),
      child: rows.isEmpty
          ? const _Empty('Não há entregas agendadas para hoje.')
          : _RowList(
              children: [
                for (final d in rows) _DeliveryRow(delivery: d, onTap: onOpen),
              ],
            ),
    );
  }
}

class _DeliveryRow extends StatelessWidget {
  const _DeliveryRow({required this.delivery, required this.onTap});

  final Delivery delivery;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final today =
        Formats.isoDate(DateTime.now()) ==
        Formats.isoDate(delivery.scheduledAt);
    final (tone, icon) = switch (delivery.status) {
      DeliveryStatus.agendada => (SemanticTone.neutral, Icons.schedule),
      DeliveryStatus.emRota => (
        SemanticTone.aqua,
        Icons.local_shipping_outlined,
      ),
      DeliveryStatus.concluida => (
        SemanticTone.success,
        Icons.check_circle_outline,
      ),
      DeliveryStatus.parcial => (SemanticTone.warning, Icons.rule),
      DeliveryStatus.falhada => (SemanticTone.danger, Icons.error_outline),
      DeliveryStatus.remarcada => (SemanticTone.info, Icons.event_repeat),
      DeliveryStatus.cancelada => (SemanticTone.neutral, Icons.cancel_outlined),
    };
    return InkWell(
      onTap: onTap,
      borderRadius: JolajuRadius.allSm,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x3),
        child: Row(
          children: [
            Container(
              width: 58,
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: today ? tokens.surfaceSunken : tokens.dangerContainer,
                borderRadius: JolajuRadius.allSm,
              ),
              child: Text(
                today
                    ? Formats.time(delivery.scheduledAt)
                    : Formats.date(delivery.scheduledAt).substring(0, 5),
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: today ? tokens.textStrong : tokens.danger,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            const SizedBox(width: JolajuSpacing.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    delivery.clientName.isEmpty
                        ? 'Cliente'
                        : delivery.clientName,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: tokens.textStrong,
                    ),
                  ),
                  Text(
                    [
                      delivery.code,
                      if (delivery.courierName.isNotEmpty) delivery.courierName,
                    ].join(' · '),
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: delivery.courierName.isEmpty
                          ? tokens.warning
                          : tokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            StatusChip(label: delivery.status.label, tone: tone, icon: icon),
          ],
        ),
      ),
    );
  }
}

// ======================================================== Últimos movimentos

class _RecentMovements extends StatelessWidget {
  const _RecentMovements({required this.movements, required this.onOpen});

  final List<FinanceMovement> movements;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return _Card(
      title: 'Últimos movimentos',
      trailing: TextButton(onPressed: onOpen, child: const Text('Ver todos')),
      padding: const EdgeInsets.symmetric(
        horizontal: JolajuSpacing.x5,
        vertical: JolajuSpacing.x2,
      ),
      child: movements.isEmpty
          ? const _Empty('Ainda não há movimentos registados.')
          : _RowList(
              children: [for (final m in movements) _MovementRow(movement: m)],
            ),
    );
  }
}

class _MovementRow extends StatelessWidget {
  const _MovementRow({required this.movement});

  final FinanceMovement movement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final series = _Series.of(context);
    final isIn = movement.type == MovementType.entrada;
    final color = isIn ? series.income : series.expense;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x3),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isIn ? Icons.south_west_rounded : Icons.north_east_rounded,
              size: 18,
              color: color,
            ),
          ),
          const SizedBox(width: JolajuSpacing.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  movement.description,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: tokens.textStrong,
                  ),
                ),
                Text(
                  '${movement.category} · ${Formats.dateTime(movement.occurredAt)}',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '${isIn ? '+' : '−'}${Formats.money(movement.amount)}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: tokens.textStrong,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
