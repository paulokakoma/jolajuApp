import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/client.dart';
import '../../data/models/finance.dart';
import '../../data/models/delivery.dart';
import '../../data/models/order.dart';
import '../widgets/pager.dart';
import '../widgets/item_details.dart';
import '../widgets/mark_delivered.dart';
import 'clients_screen.dart' show showCreateClientDialog;
import 'detail_parts.dart';
import 'order_edit.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';
import '../widgets/status_chip.dart';

/// Diálogo de nova encomenda (com entrega associada). Devolve a encomenda
/// criada, ou `null` se foi cancelado ou não há clientes.
Future<Order?> showCreateOrderDialog(
  BuildContext context, {
  Client? client,
}) async {
  final clients = await context.read<AppDependencies>().clients.list();
  if (!context.mounted) return null;
  return showDialog<Order>(
    context: context,
    builder: (_) => _CreateOrderDialog(clients: clients, initial: client),
  );
}

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({
    super.key,
    this.initialQuery = '',
    required this.onDataChanged,
  });

  final String initialQuery;
  final VoidCallback onDataChanged;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  late final TextEditingController _searchController;
  _OrderView _view = _OrderView.todas;
  List<Order> _orders = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialQuery);
    _load();
  }

  @override
  void didUpdateWidget(covariant OrdersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialQuery != widget.initialQuery &&
        widget.initialQuery != _searchController.text) {
      _searchController.text = widget.initialQuery;
      _load();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    // O ecrã pode ter sido recriado (dados alterados) antes de carregar.
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final deps = context.read<AppDependencies>();
      final items = await deps.orders.list(
        statuses: _view.statuses,
        query: _searchController.text,
      );
      final deliveries = await deps.deliveries.byOrder();
      if (!mounted) return;
      setState(() {
        _orders = items;
        _deliveryOf = deliveries;
        _selected.retainAll({for (final o in items) o.clientId});
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  /// Entrega de cada encomenda (dia da entrega e remarcação).
  Map<String, Delivery> _deliveryOf = const {};

  Future<void> _reschedule(Order order) async {
    final delivery = _deliveryOf[order.id];
    if (delivery == null) return;
    if (await rescheduleDelivery(context, delivery)) {
      widget.onDataChanged();
      await _load();
    }
  }

  Future<void> _markDelivered(Order order) async {
    final delivery = await context.read<AppDependencies>().deliveries.forOrder(
      order.id,
    );
    if (delivery == null || !mounted) return;
    if (await confirmMarkDelivered(context, delivery)) {
      widget.onDataChanged();
      await _load();
    }
  }

  Future<void> _openCreateDialog() async {
    final deps = context.read<AppDependencies>();
    final created = await showCreateOrderDialog(context);
    if (created == null || !mounted) return;
    widget.onDataChanged();
    await deps.sync.refreshCounts();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Encomenda ${created.code} e entrega associada criadas localmente.',
        ),
      ),
    );
  }

  Future<void> _edit(Order order) async {
    if (!await showEditOrderDialog(context, order.id) || !mounted) return;
    widget.onDataChanged();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Encomenda ${order.code} guardada.')),
    );
  }

  /// Uma linha por cliente (a ordem da lista é a das encomendas).
  List<List<Order>> get _groups {
    final byClient = <String, List<Order>>{};
    for (final o in _orders) {
      (byClient[o.clientId] ??= []).add(o);
    }
    // Primeiro quem tem a entrega mais próxima; sem entregas por fazer no fim.
    final groups = byClient.values.toList();
    final far = DateTime.utc(9999);
    groups.sort((a, b) => (_nextOf(a) ?? far).compareTo(_nextOf(b) ?? far));
    return groups;
  }

  /// Dia da próxima entrega por fazer do cliente.
  DateTime? _nextOf(List<Order> group) {
    DateTime? next;
    for (final o in group) {
      if (o.status == OrderStatus.concluida ||
          o.status == OrderStatus.cancelada) {
        continue;
      }
      final at = _deliveryOf[o.id]?.scheduledAt;
      if (at != null && (next == null || at.isBefore(next))) next = at;
    }
    return next;
  }

  /// Encomenda gerada por uma subscrição (já paga com o plano).
  static bool _inPlan(Order o) => o.description.startsWith('Subscrição');

  static double _payable(List<Order> group) => group
      .where((o) => !_inPlan(o))
      .fold<double>(0, (a, o) => a + o.totalAmount);

  /// Por entregar conta só a próxima de cada cliente (0 ou 1): as
  /// seguintes só aparecem quando esta for entregue ou cancelada.
  static int _openCount(List<Order> group) =>
      group.any(
        (o) =>
            o.status != OrderStatus.concluida &&
            o.status != OrderStatus.cancelada,
      )
      ? 1
      : 0;

  /// As feitas e a próxima por fazer (a de entrega mais cedo).
  List<Order> _visible(List<Order> group) {
    bool open(Order o) =>
        o.status != OrderStatus.concluida && o.status != OrderStatus.cancelada;
    DateTime when(Order o) => _deliveryOf[o.id]?.scheduledAt ?? o.createdAt;
    final pending = group.where(open).toList()
      ..sort((a, b) => when(a).compareTo(when(b)));
    return [
      if (pending.isNotEmpty) pending.first,
      ...group.where((o) => !open(o)),
    ];
  }

  /// Encomendas visíveis do cliente: as feitas e só a próxima por fazer.
  static int _visibleCount(List<Order> group) =>
      group
          .where(
            (o) =>
                o.status == OrderStatus.concluida ||
                o.status == OrderStatus.cancelada,
          )
          .length +
      _openCount(group);

  /// Cliente aberto na página de detalhes das encomendas.
  // Guardado fora do estado: sobrevive ao ecrã ser recriado (sincronização).
  static String? _openedClient;

  void _openClient(String clientId) => setState(() {
    _openedClient = clientId;
    _pageClient = 0;
  });

  /// Encomenda aberta nos detalhes (dentro da página do cliente).
  static String? _openedOrder;
  int _pageMain = 0;
  int _pageClient = 0;

  Widget _orderDetails(Order o, List<Order> mine) {
    void back() => setState(() => _openedOrder = null);
    bool open(Order x) =>
        x.status != OrderStatus.concluida && x.status != OrderStatus.cancelada;
    DateTime when(Order x) => _deliveryOf[x.id]?.scheduledAt ?? x.createdAt;
    final pending = mine.where(open).toList()
      ..sort((a, b) => when(a).compareTo(when(b)));
    final isNext = pending.isNotEmpty && pending.first.id == o.id;
    final delivery = _deliveryOf[o.id];
    return ItemDetails(
      backLabel: o.clientName,
      onBack: back,
      title: 'Encomenda ${o.code}',
      subtitle: delivery == null
          ? 'Sem entrega marcada'
          : 'Entrega a ${Formats.date(delivery.scheduledAt)}',
      status: _OrderStatusChip(status: o.status),
      actions: [
        ItemAction(
          label: 'Fazer entrega',
          icon: Icons.local_shipping_outlined,
          primary: true,
          // Só a entrega mais próxima se pode fazer.
          onPressed: open(o) && isNext ? () => _markDelivered(o) : null,
        ),
        ItemAction(
          label: 'Remarcar',
          icon: Icons.event_repeat_rounded,
          onPressed: open(o) && delivery != null ? () => _reschedule(o) : null,
        ),
        ItemAction(
          label: 'Editar',
          icon: Icons.edit_outlined,
          onPressed: () => _edit(o),
        ),
        ItemAction(
          label: 'Apagar',
          icon: Icons.delete_outline_rounded,
          destructive: true,
          onPressed: () async {
            await _delete(o);
            if (mounted && !_orders.any((x) => x.id == o.id)) back();
          },
        ),
      ],
      stats: [
        DetailStat(label: 'Garrafões', value: '${o.bottlesFull}'),
        _inPlan(o)
            ? const DetailStat(label: 'Total', value: 'No plano')
            : DetailStat(
                label: 'Total',
                value: Formats.money(o.totalAmount, withSymbol: false),
                unit: 'AOA',
              ),
      ],
      fields: [
        ('Cliente', '${o.clientName} · ${o.clientPhone}'),
        ('Descrição', o.description),
        ('Entrega', delivery == null ? '' : Formats.date(delivery.scheduledAt)),
        ('Entregador', delivery?.courierName ?? ''),
        ('Criada em', Formats.dateTime(o.createdAt)),
        ('Notas', o.notes ?? ''),
      ],
    );
  }

  Future<void> _newFor(Order sample) async {
    final client = await context.read<AppDependencies>().clients.findById(
      sample.clientId,
    );
    if (!mounted) return;
    final created = await showCreateOrderDialog(context, client: client);
    if (created == null || !mounted) return;
    widget.onDataChanged();
    await _load();
  }

  /// Clientes marcados na tabela: apaga todas as encomendas deles.
  final Set<String> _selected = {};

  /// Caixas de seleção visíveis (modo de apagar várias).
  bool _selecting = false;

  Future<void> _deleteSelected() async {
    final chosen = [
      for (final o in _orders)
        if (_selected.contains(o.clientId)) o,
    ];
    if (chosen.isEmpty) return;
    final ok = await showConfirmDialog(
      context,
      title: chosen.length == 1
          ? 'Apagar 1 encomenda?'
          : 'Apagar ${chosen.length} encomendas?',
      message:
          'As encomendas e as entregas delas deixam de existir. Os pagamentos '
          'já registados ficam nas Finanças (pode apagá-los lá).',
      confirmLabel: 'Apagar',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final deps = context.read<AppDependencies>();
    for (final o in chosen) {
      await deps.orders.deleteLocal(o.id);
    }
    _selected.clear();
    widget.onDataChanged();
    await deps.sync.refreshCounts();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          chosen.length == 1
              ? '1 encomenda apagada.'
              : '${chosen.length} encomendas apagadas.',
        ),
      ),
    );
  }

  Future<void> _delete(Order order) async {
    final deleted = await confirmDeleteOrder(
      context,
      orderId: order.id,
      code: order.code,
    );
    if (!deleted || !mounted) return;
    // Sai logo da tabela; a leitura da base confirma a seguir.
    setState(
      () => _orders = [
        for (final o in _orders)
          if (o.id != order.id) o,
      ],
    );
    widget.onDataChanged();
    await context.read<AppDependencies>().sync.refreshCounts();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Encomenda ${order.code} apagada.')));
  }

  @override
  Widget build(BuildContext context) {
    final opened = _openedClient;
    if (opened != null) {
      final mine = [
        for (final o in _orders)
          if (o.clientId == opened) o,
      ];
      if (mine.isNotEmpty) {
        final order = mine.where((o) => o.id == _openedOrder).firstOrNull;
        if (order != null) return _orderDetails(order, mine);
        return _ClientOrdersPage(
          orders: mine,
          deliveryOf: _deliveryOf,
          onBack: () => setState(() => _openedClient = null),
          onNew: () => _newFor(mine.first),
          onOpen: (o) => setState(() => _openedOrder = o.id),
          onDelivered: _markDelivered,
          page: _pageClient,
          onPage: (p) => setState(() => _pageClient = p),
        );
      }
      // Cliente ficou sem encomendas: volta à lista.
      _openedClient = null;
    }
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);

    return Padding(
      padding: const EdgeInsets.all(JolajuSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 280,
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => _load(),
                  decoration: const InputDecoration(
                    hintText: 'Pesquisar por código ou cliente...',
                    prefixIcon: Icon(Icons.search_rounded, size: 18),
                  ),
                ),
              ),
              const SizedBox(width: JolajuSpacing.x4),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final view in _OrderView.values) ...[
                        ChoiceChip(
                          label: Text(view.label),
                          selected: _view == view,
                          onSelected: (_) {
                            setState(() => _view = view);
                            _load();
                          },
                        ),
                        const SizedBox(width: JolajuSpacing.x2),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(width: JolajuSpacing.x4),
              if (_orders.isNotEmpty)
                TextButton.icon(
                  onPressed: () => setState(() {
                    _selecting = !_selecting;
                    _selected.clear();
                  }),
                  icon: Icon(
                    _selecting ? Icons.close_rounded : Icons.checklist_rounded,
                    size: 18,
                  ),
                  label: Text(_selecting ? 'Concluído' : 'Selecionar'),
                ),
              const SizedBox(width: JolajuSpacing.x2),
              if (_selecting && _selected.isNotEmpty) ...[
                OutlinedButton.icon(
                  onPressed: _deleteSelected,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: JolajuColors.danger,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: Text(
                    'Apagar ${_selected.length == 1 ? '1 cliente' : '${_selected.length} clientes'}',
                  ),
                ),
                const SizedBox(width: JolajuSpacing.x2),
              ],
              FilledButton.icon(
                onPressed: _openCreateDialog,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Nova encomenda'),
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x5),

          Expanded(
            child: SectionCard(
              title: 'Encomendas',
              subtitle: '${_orders.length} encomenda(s) registada(s)',
              padding: EdgeInsets.zero,
              child: _loading
                  ? const TableSkeleton(columns: 5)
                  : _error != null
                  ? EmptyState(
                      icon: Icons.error_outline,
                      title: 'Erro ao carregar encomendas',
                      message: _error!,
                      actionLabel: 'Tentar novamente',
                      actionIcon: Icons.refresh_rounded,
                      onAction: _load,
                    )
                  : _orders.isEmpty
                  ? EmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: 'Ainda não há encomendas',
                      message: 'Crie uma encomenda para gerar automaticamente a entrega correspondente.',
                      actionLabel: 'Nova encomenda',
                      onAction: _openCreateDialog,
                    )
                  : LayoutBuilder(
                      builder: (context, box) {
                        final body = theme.textTheme.bodyLarge?.copyWith(
                          color: tokens.textStrong,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        );
                        final muted = body?.copyWith(color: tokens.textMuted);
                        return SingleChildScrollView(
                          child: PagedTable(
                            total: _groups.length,
                            page: _pageMain,
                            onPage: (p) => setState(() => _pageMain = p),
                            table: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minWidth: box.maxWidth,
                                ),
                                child: DataTable(
                                  showCheckboxColumn: _selecting,
                                  headingRowHeight: 52,
                                  dataRowMinHeight: 68,
                                  dataRowMaxHeight: 68,
                                  horizontalMargin: JolajuSpacing.x6,
                                  columnSpacing: JolajuSpacing.x8,
                                  dividerThickness: 0.6,
                                  headingTextStyle: theme.textTheme.labelLarge
                                      ?.copyWith(
                                        color: tokens.textMuted,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.6,
                                      ),
                                  dataTextStyle: body,
                                  columns: const [
                                    DataColumn(label: Text('CLIENTE')),
                                    DataColumn(label: Text('ENCOMENDAS')),
                                    DataColumn(
                                      numeric: true,
                                      label: Text('GARRAFÕES'),
                                    ),
                                    DataColumn(
                                      numeric: true,
                                      label: Text('TOTAL (AOA)'),
                                    ),
                                    DataColumn(label: Text('PRÓXIMA ENTREGA')),
                                  ],
                                  rows: [
                                    for (final group in pageOf(
                                      _groups,
                                      _pageMain,
                                    ))
                                      DataRow(
                                        selected: _selected.contains(
                                          group.first.clientId,
                                        ),
                                        onSelectChanged: (on) {
                                          final id = group.first.clientId;
                                          if (!_selecting) {
                                            _openClient(id);
                                            return;
                                          }
                                          setState(() {
                                            if (on ?? false) {
                                              _selected.add(id);
                                            } else {
                                              _selected.remove(id);
                                            }
                                          });
                                        },
                                        cells: [
                                          DataCell(
                                            Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  group.first.clientName,
                                                  style: theme
                                                      .textTheme
                                                      .titleMedium
                                                      ?.copyWith(
                                                        color:
                                                            tokens.textStrong,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                ),
                                                Text(
                                                  group.first.clientPhone,
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: tokens.textMuted,
                                                      ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          DataCell(
                                            Text.rich(
                                              TextSpan(
                                                text: '${_visibleCount(group)}',
                                                children: [
                                                  if (_openCount(group) > 0)
                                                    TextSpan(
                                                      text:
                                                          '  · ${_openCount(group)} por entregar',
                                                      style: muted,
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              '${_visible(group).fold<int>(0, (a, o) => a + o.bottlesFull)}',
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              Formats.money(
                                                _payable(_visible(group)),
                                                withSymbol: false,
                                              ),
                                              style: body?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            _DeliveryDate(
                                              at: _nextOf(group),
                                              style: muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ClientOrdersPage extends StatelessWidget {
  const _ClientOrdersPage({
    required this.orders,
    required this.deliveryOf,
    required this.onBack,
    required this.onNew,
    required this.onOpen,
    required this.onDelivered,
    required this.page,
    required this.onPage,
  });

  final List<Order> orders;
  final Future<void> Function(Order) onDelivered;
  final ValueChanged<Order> onOpen;
  final int page;
  final ValueChanged<int> onPage;
  final Map<String, Delivery> deliveryOf;
  final VoidCallback onBack;
  final VoidCallback onNew;

  static bool _open(Order o) =>
      o.status != OrderStatus.concluida && o.status != OrderStatus.cancelada;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final first = orders.first;
    // Por fazer, da mais próxima para a mais distante; depois as feitas.
    DateTime when(Order o) => deliveryOf[o.id]?.scheduledAt ?? o.createdAt;
    final pending = orders.where(_open).toList()
      ..sort((a, b) => when(a).compareTo(when(b)));
    final done = orders.where((o) => !_open(o)).toList()
      ..sort((a, b) => when(b).compareTo(when(a)));
    // Só a próxima por fazer aparece; as seguintes ficam escondidas até
    // esta ser entregue ou cancelada.
    final sorted = [if (pending.isNotEmpty) pending.first, ...done];
    // As seguintes ficam a cinzento: só a mais próxima se pode fazer.
    final nextId = pending.isEmpty ? null : pending.first.id;
    final open = pending.isEmpty ? 0 : 1;
    final bottles = sorted.fold<int>(0, (a, o) => a + o.bottlesFull);
    final total = _OrdersScreenState._payable(sorted);
    final body = theme.textTheme.bodyLarge?.copyWith(
      color: tokens.textStrong,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final muted = body?.copyWith(color: tokens.textMuted);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(JolajuSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailHeader(
            backLabel: 'Encomendas',
            onBack: onBack,
            title: first.clientName,
            subtitle: first.clientPhone,
            actions: [
              FilledButton.icon(
                onPressed: onNew,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Nova encomenda'),
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x6),
          DetailStats(
            children: [
              DetailStat(label: 'Encomendas', value: '${sorted.length}'),
              DetailStat(label: 'Por entregar', value: '$open'),
              DetailStat(label: 'Garrafões', value: '$bottles'),
              DetailStat(
                label: 'Total',
                value: Formats.money(total, withSymbol: false),
                unit: 'AOA',
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x5),
          SectionCard(
            title: 'Encomendas',
            padding: EdgeInsets.zero,
            child: PagedTable(
              total: sorted.length,
              page: page,
              onPage: onPage,
              table: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: box.maxWidth),
                    child: DataTable(
                      showCheckboxColumn: false,
                      headingRowHeight: 52,
                      dataRowMinHeight: 64,
                      dataRowMaxHeight: 64,
                      horizontalMargin: JolajuSpacing.x6,
                      columnSpacing: JolajuSpacing.x8,
                      dividerThickness: 0.6,
                      headingTextStyle: theme.textTheme.labelLarge?.copyWith(
                        color: tokens.textMuted,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                      dataTextStyle: body,
                      columns: const [
                        DataColumn(label: Text('CÓDIGO')),
                        DataColumn(label: Text('ENTREGA')),
                        DataColumn(numeric: true, label: Text('GARRAFÕES')),
                        DataColumn(numeric: true, label: Text('TOTAL (AOA)')),
                        DataColumn(label: Text('ESTADO')),
                      ],
                      rows: [
                        for (final o in pageOf(sorted, page))
                          detailsRow(
                            onOpen: () => onOpen(o),
                            cells: [
                              for (final cell in <Widget>[
                                Text(o.code, style: muted),
                                _DeliveryDate(
                                  at: _open(o)
                                      ? deliveryOf[o.id]?.scheduledAt
                                      : null,
                                  done: _open(o)
                                      ? null
                                      : deliveryOf[o.id]?.scheduledAt,
                                ),

                                Text('${o.bottlesFull}'),
                                _OrdersScreenState._inPlan(o)
                                    ? Text('Incluído no plano', style: muted)
                                    : Text(
                                        Formats.money(
                                          o.totalAmount,
                                          withSymbol: false,
                                        ),
                                        style: body?.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),

                                _open(o)
                                    ? FilledButton.icon(
                                        // Só a entrega mais próxima se pode
                                        // fazer; as seguintes ficam inativas.
                                        onPressed: o.id == nextId
                                            ? () => onDelivered(o)
                                            : null,
                                        icon: const Icon(
                                          Icons.local_shipping_outlined,
                                          size: 18,
                                        ),
                                        label: const Text('Fazer entrega'),
                                      )
                                    : _OrderStatusChip(status: o.status),
                              ])
                                DataCell(
                                  _open(o) && o.id != nextId
                                      ? Opacity(opacity: 0.45, child: cell)
                                      : cell,
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dia da entrega; por fazer e com o dia já passado, a vermelho com o
/// atraso ("18/12 · atrasada 8 dias").
class _DeliveryDate extends StatelessWidget {
  const _DeliveryDate({this.at, this.done, this.style});

  /// Entrega por fazer.
  final DateTime? at;

  /// Entrega já feita ou cancelada (só a data, sem atraso).
  final DateTime? done;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final when = at ?? done;
    if (when == null) return Text('—', style: style);
    final local = when.toLocal();
    final now = DateTime.now();
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(local.year, local.month, local.day)).inDays;
    if (at == null || days <= 0) {
      return Text(
        days == 0 && at != null ? 'Hoje' : Formats.date(when),
        style: style,
      );
    }
    return Text(
      '${Formats.date(when)} · atrasada ${days == 1 ? '1 dia' : '$days dias'}',
      style: (style ?? const TextStyle()).copyWith(
        color: JolajuColors.danger,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _OrderStatusChip extends StatelessWidget {
  const _OrderStatusChip({required this.status});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final (tone, icon) = switch (status) {
      OrderStatus.nova => (SemanticTone.info, Icons.fiber_new_outlined),
      OrderStatus.confirmada => (SemanticTone.info, Icons.check_outlined),
      OrderStatus.emPreparacao => (
        SemanticTone.primary,
        Icons.inventory_2_outlined,
      ),
      OrderStatus.emEntrega => (
        SemanticTone.aqua,
        Icons.local_shipping_outlined,
      ),
      OrderStatus.concluida => (
        SemanticTone.success,
        Icons.check_circle_outline,
      ),
      OrderStatus.cancelada => (SemanticTone.neutral, Icons.cancel_outlined),
    };
    return StatusChip(
      // Palavras que dizem ao gestor o que falta, não o estado interno.
      label: switch (status) {
        OrderStatus.concluida => 'Entregue',
        OrderStatus.emEntrega => 'A caminho',
        OrderStatus.cancelada => 'Cancelada',
        _ => 'Por entregar',
      },
      tone: tone,
      icon: icon,
    );
  }
}

class _CreateOrderDialog extends StatefulWidget {
  const _CreateOrderDialog({required this.clients, this.initial});

  final List<Client> clients;
  final Client? initial;

  @override
  State<_CreateOrderDialog> createState() => _CreateOrderDialogState();
}

class _CreateOrderDialogState extends State<_CreateOrderDialog> {
  final _formKey = GlobalKey<FormState>();
  Client? _selectedClient;

  /// Clientes para a pesquisa (inclui os criados aqui).
  late final List<Client> _clients = [...widget.clients];

  static String _label(Client c) => '${c.name} · ${c.phone}';

  /// Cliente novo criado sem sair da encomenda; fica escolhido.
  Future<void> _quickAddClient() async {
    final created = await showCreateClientDialog(context);
    if (created == null || !mounted) return;
    setState(() {
      _clients.insert(0, created);
      _pick(created);
    });
  }

  void _pick(Client value) {
    _selectedClient = value;
    if (_anonymousClient) {
      _bottlesEmptyController.text = _bottlesFullController.text;
    }
  }

  final _bottlesFullController = TextEditingController(text: '2');
  final _bottlesEmptyController = TextEditingController(text: '2');
  final _unitPriceController = TextEditingController(text: '1500');
  final _descriptionController = TextEditingController(
    text: 'Água purificada 20L',
  );
  final _notesController = TextEditingController();
  DateTime _scheduledAt = DateTime.now().add(const Duration(hours: 2));
  PaymentMethod _paymentMethod = PaymentMethod.dinheiro;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null) {
      _pick(
        widget.clients.firstWhere(
          (c) => c.id == initial.id,
          orElse: () => initial,
        ),
      );
    }
    // Preço do garrafão definido em Configurações › Produtos e preços.
    context.read<AppDependencies>().settings.bottlePrice().then((price) {
      if (!mounted) return;
      setState(() => _unitPriceController.text = price.toStringAsFixed(0));
    });
  }

  @override
  void dispose() {
    _bottlesFullController.dispose();
    _bottlesEmptyController.dispose();
    _unitPriceController.dispose();
    _descriptionController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  double get _computedTotal {
    final qty = int.tryParse(_bottlesFullController.text.trim()) ?? 0;
    final price =
        double.tryParse(
          _unitPriceController.text.trim().replaceAll(',', '.'),
        ) ??
        0;
    return qty * price;
  }

  bool get _anonymousClient =>
      _selectedClient != null && _isAnonymous(_selectedClient!);

  static bool _isAnonymous(Client client) =>
      const {'ANONIMO', 'INDEPENDENTE'}.contains(client.customerType);

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _scheduledAt,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _scheduledAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _scheduledAt.hour,
        _scheduledAt.minute,
      );
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_anonymousClient && _computedTotal <= 0) {
      setState(() {
        _error = 'Indique um total maior do que zero para cobrar no pedido.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final full = int.tryParse(_bottlesFullController.text.trim()) ?? 0;
      final empty = int.tryParse(_bottlesEmptyController.text.trim()) ?? 0;
      final auth = context.read<AuthController>();
      final created = await context.read<AppDependencies>().orders.createLocal(
        client: _selectedClient!,
        bottlesFull: full,
        bottlesEmpty: _anonymousClient ? full : empty,
        totalAmount: _computedTotal,
        description: _descriptionController.text,
        paymentMethod: _anonymousClient ? _paymentMethod : null,
        responsible: auth.displayName,
        notes: _notesController.text,
        scheduledAt: _scheduledAt,
      );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on AppException catch (exception) {
      setState(() {
        _error = exception.message;
        _saving = false;
      });
    } catch (error) {
      setState(() {
        _error = 'Não foi possível criar a encomenda: $error';
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);

    return AlertDialog(
      title: const Text('Nova encomenda'),
      content: SizedBox(
        width: JolajuSizes.dialogMd,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(JolajuSpacing.x3),
                    decoration: BoxDecoration(
                      color: tokens.dangerContainer,
                      borderRadius: JolajuRadius.allMd,
                    ),
                    child: Text(
                      _error!,
                      style: TextStyle(color: tokens.onDangerContainer),
                    ),
                  ),
                  const SizedBox(height: JolajuSpacing.x3),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Autocomplete<Client>(
                        key: ValueKey(_selectedClient?.id),
                        initialValue: TextEditingValue(
                          text: _selectedClient == null
                              ? ''
                              : _label(_selectedClient!),
                        ),
                        displayStringForOption: _label,
                        optionsBuilder: (value) {
                          final q = value.text.trim().toLowerCase();
                          final digits = q.replaceAll(RegExp(r'\D'), '');
                          return _clients
                              .where(
                                (c) =>
                                    q.isEmpty ||
                                    c.name.toLowerCase().contains(q) ||
                                    (digits.isNotEmpty &&
                                        c.phone
                                            .replaceAll(RegExp(r'\D'), '')
                                            .contains(digits)),
                              )
                              .take(12);
                        },
                        onSelected: (value) => setState(() => _pick(value)),
                        fieldViewBuilder:
                            (context, controller, focus, onSubmitted) =>
                                TextFormField(
                                  controller: controller,
                                  focusNode: focus,
                                  autofocus: _selectedClient == null,
                                  decoration: const InputDecoration(
                                    labelText: 'Cliente *',
                                    hintText: 'Pesquisar por nome ou telefone',
                                    prefixIcon: Icon(Icons.search_rounded),
                                  ),
                                  validator: (_) => _selectedClient == null
                                      ? 'Escolha ou crie o cliente.'
                                      : null,
                                ),
                      ),
                    ),
                    const SizedBox(width: JolajuSpacing.x2),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: IconButton.filledTonal(
                        tooltip: 'Novo cliente',
                        onPressed: _quickAddClient,
                        icon: const Icon(Icons.person_add_alt_1_outlined),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: JolajuSpacing.x3),
                TextFormField(
                  controller: _descriptionController,
                  decoration: const InputDecoration(labelText: 'Descrição *'),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Indique a descrição dos produtos.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: JolajuSpacing.x3),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _bottlesFullController,
                        keyboardType: TextInputType.number,
                        onChanged: (value) => setState(() {
                          if (_anonymousClient) {
                            _bottlesEmptyController.text = value;
                          }
                        }),
                        decoration: const InputDecoration(
                          labelText: 'Garrafões cheios *',
                        ),
                        validator: (value) {
                          final n = int.tryParse(value?.trim() ?? '');
                          if (n == null || n < 1) return 'Mínimo 1';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: JolajuSpacing.x3),
                    Expanded(
                      child: TextFormField(
                        controller: _bottlesEmptyController,
                        keyboardType: TextInputType.number,
                        readOnly: _anonymousClient,
                        decoration: InputDecoration(
                          labelText: _anonymousClient
                              ? 'Vazios (1 por cheio)'
                              : 'Vazios a recolher',
                        ),
                      ),
                    ),
                    const SizedBox(width: JolajuSpacing.x3),
                    Expanded(
                      child: TextFormField(
                        controller: _unitPriceController,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Preço unitário (AOA)',
                        ),
                      ),
                    ),
                  ],
                ),
                if (_anonymousClient) ...[
                  const SizedBox(height: JolajuSpacing.x3),
                  DropdownButtonFormField<PaymentMethod>(
                    initialValue: _paymentMethod,
                    decoration: const InputDecoration(
                      labelText: 'Pagamento no pedido *',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: PaymentMethod.dinheiro,
                        child: Text('Cash'),
                      ),
                      DropdownMenuItem(
                        value: PaymentMethod.multicaixa,
                        child: Text('TPA'),
                      ),
                      DropdownMenuItem(
                        value: PaymentMethod.transferencia,
                        child: Text('Transferência'),
                      ),
                    ],
                    onChanged: (method) {
                      if (method != null) {
                        setState(() => _paymentMethod = method);
                      }
                    },
                  ),
                ],
                const SizedBox(height: JolajuSpacing.x3),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _pickDate,
                        icon: const Icon(Icons.event_outlined, size: 18),
                        label: Text('Entrega: ${Formats.date(_scheduledAt)}'),
                      ),
                    ),
                    const SizedBox(width: JolajuSpacing.x4),
                    Text(
                      'Total: ${Formats.money(_computedTotal)}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: tokens.textStrong,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: JolajuSpacing.x3),
                const SizedBox(height: JolajuSpacing.x3),
                TextFormField(
                  controller: _notesController,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Observações'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'A guardar...' : 'Criar encomenda'),
        ),
      ],
    );
  }
}

/// Filtros da lista: os estados intermédios juntam-se em "Em aberto".
enum _OrderView {
  // Todas menos as canceladas (essas têm o seu próprio filtro).
  todas('Todas', {
    OrderStatus.nova,
    OrderStatus.confirmada,
    OrderStatus.emPreparacao,
    OrderStatus.emEntrega,
    OrderStatus.concluida,
  }),
  abertas('Em aberto', {
    OrderStatus.nova,
    OrderStatus.confirmada,
    OrderStatus.emPreparacao,
    OrderStatus.emEntrega,
  }),
  concluidas('Concluídas', {OrderStatus.concluida}),
  canceladas('Canceladas', {OrderStatus.cancelada});

  const _OrderView(this.label, this.statuses);
  final String label;
  final Set<OrderStatus>? statuses;
}
