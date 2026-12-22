import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/client.dart';
import '../../data/models/finance.dart';
import '../../data/models/order.dart';
import '../../data/models/managed_user.dart';
import '../widgets/courier_picker.dart';
import '../widgets/confirm_dialog.dart';
import 'order_edit.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';
import '../widgets/status_chip.dart';

/// Diálogo de nova encomenda (com entrega associada). Devolve a encomenda
/// criada, ou `null` se foi cancelado ou não há clientes.
Future<Order?> showCreateOrderDialog(BuildContext context) async {
  final clients = await context.read<AppDependencies>().clients.list();
  if (!context.mounted) return null;
  if (clients.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Registe primeiro um cliente antes de criar uma encomenda.',
        ),
      ),
    );
    return null;
  }
  return showDialog<Order>(
    context: context,
    builder: (_) => _CreateOrderDialog(clients: clients),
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
      final items = await context.read<AppDependencies>().orders.list(
        statuses: _view.statuses,
        query: _searchController.text,
      );
      if (!mounted) return;
      setState(() {
        _orders = items;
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

  Future<void> _delete(Order order) async {
    final deleted = await confirmDeleteOrder(
      context,
      orderId: order.id,
      code: order.code,
    );
    if (!deleted || !mounted) return;
    widget.onDataChanged();
    await context.read<AppDependencies>().sync.refreshCounts();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Encomenda ${order.code} apagada.')));
  }

  Future<void> _changeStatus(Order order, OrderStatus next) async {
    if (next == OrderStatus.cancelada) {
      final confirmed = await showConfirmDialog(
        context,
        title: 'Cancelar encomenda ${order.code}',
        message: 'Esta operação altera o estado da encomenda para cancelada.',
        confirmLabel: 'Cancelar encomenda',
        destructive: true,
      );
      if (!confirmed || !mounted) return;
    }
    try {
      final deps = context.read<AppDependencies>();
      await deps.orders.changeStatus(order, next);
      widget.onDataChanged();
      await deps.sync.refreshCounts();
      await _load();
    } on AppException catch (exception) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(exception.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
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
                  ? const TableSkeleton(columns: 7)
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
                  : SingleChildScrollView(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          columns: const [
                            DataColumn(label: Text('CÓDIGO')),
                            DataColumn(label: Text('CLIENTE')),
                            DataColumn(label: Text('DESCRIÇÃO')),
                            DataColumn(numeric: true, label: Text('CHEIOS')),
                            DataColumn(numeric: true, label: Text('VAZIOS')),
                            DataColumn(
                              numeric: true,
                              label: Text('TOTAL (AOA)'),
                            ),
                            DataColumn(label: Text('ESTADO')),
                            DataColumn(label: Text('SINCRONIZAÇÃO')),
                            DataColumn(label: Text('AÇÕES')),
                          ],
                          rows: [
                            for (final order in _orders)
                              DataRow(
                                cells: [
                                  DataCell(
                                    Text(
                                      order.code,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: tokens.textMuted,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ),
                                  DataCell(
                                    Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          order.clientName,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                color: tokens.textStrong,
                                              ),
                                        ),
                                        Text(
                                          order.clientPhone,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  DataCell(
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 220,
                                      ),
                                      child: Text(
                                        order.description,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      '${order.bottlesFull}',
                                      style: const TextStyle(
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      '${order.bottlesEmpty}',
                                      style: const TextStyle(
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      Formats.money(
                                        order.totalAmount,
                                        withSymbol: false,
                                      ),
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            color: tokens.textStrong,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                    ),
                                  ),
                                  DataCell(
                                    _OrderStatusChip(status: order.status),
                                  ),
                                  DataCell(
                                    SyncStatusChip(
                                      syncStatus: order.syncStatus,
                                    ),
                                  ),
                                  DataCell(
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        order.status == OrderStatus.concluida ||
                                                order.status ==
                                                    OrderStatus.cancelada
                                            ? Text(
                                                'Fechada',
                                                style:
                                                    theme.textTheme.bodySmall,
                                              )
                                            : PopupMenuButton<OrderStatus>(
                                                tooltip: 'Alterar estado',
                                                onSelected: (next) =>
                                                    _changeStatus(order, next),
                                                itemBuilder: (_) => [
                                                  if (order.status ==
                                                      OrderStatus.nova)
                                                    const PopupMenuItem(
                                                      value: OrderStatus
                                                          .confirmada,
                                                      child: Text('Confirmar'),
                                                    ),
                                                  if (order.status !=
                                                      OrderStatus.emPreparacao)
                                                    const PopupMenuItem(
                                                      value: OrderStatus
                                                          .emPreparacao,
                                                      child: Text(
                                                        'Em preparação',
                                                      ),
                                                    ),
                                                  if (order.status !=
                                                      OrderStatus.emEntrega)
                                                    const PopupMenuItem(
                                                      value:
                                                          OrderStatus.emEntrega,
                                                      child: Text('Em entrega'),
                                                    ),
                                                  const PopupMenuItem(
                                                    value:
                                                        OrderStatus.cancelada,
                                                    child: Text('Cancelar'),
                                                  ),
                                                ],
                                                child: const Padding(
                                                  padding: EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 4,
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Text('Estado'),
                                                      Icon(
                                                        Icons.arrow_drop_down,
                                                        size: 18,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                        TextButton(
                                          onPressed: () => _edit(order),
                                          child: const Text('Editar'),
                                        ),
                                        TextButton(
                                          onPressed: () => _delete(order),
                                          style: TextButton.styleFrom(
                                            foregroundColor:
                                                JolajuColors.danger,
                                          ),
                                          child: const Text('Apagar'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                          ],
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
    return StatusChip(label: status.label, tone: tone, icon: icon);
  }
}

class _CreateOrderDialog extends StatefulWidget {
  const _CreateOrderDialog({required this.clients});

  final List<Client> clients;

  @override
  State<_CreateOrderDialog> createState() => _CreateOrderDialogState();
}

class _CreateOrderDialogState extends State<_CreateOrderDialog> {
  final _formKey = GlobalKey<FormState>();
  late Client _selectedClient;
  final _bottlesFullController = TextEditingController(text: '2');
  final _bottlesEmptyController = TextEditingController(text: '2');
  final _unitPriceController = TextEditingController(text: '1500');
  final _descriptionController = TextEditingController(
    text: 'Água purificada 20L',
  );
  final _notesController = TextEditingController();
  DateTime _scheduledAt = DateTime.now().add(const Duration(hours: 2));
  ManagedUser? _courier;
  PaymentMethod _paymentMethod = PaymentMethod.dinheiro;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedClient = widget.clients.firstWhere(
      (c) => c.isActive,
      orElse: () => widget.clients.first,
    );
    if (_isAnonymous(_selectedClient)) {
      _bottlesEmptyController.text = _bottlesFullController.text;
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

  bool get _anonymousClient => _isAnonymous(_selectedClient);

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
        client: _selectedClient,
        bottlesFull: full,
        bottlesEmpty: _anonymousClient ? full : empty,
        totalAmount: _computedTotal,
        description: _descriptionController.text,
        paymentMethod: _anonymousClient ? _paymentMethod : null,
        responsible: auth.displayName,
        notes: _notesController.text,
        scheduledAt: _scheduledAt,
        courierId: _courier?.id,
        courierName: _courier?.fullName,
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
                DropdownButtonFormField<Client>(
                  initialValue: _selectedClient,
                  decoration: const InputDecoration(labelText: 'Cliente *'),
                  items: [
                    for (final client in widget.clients)
                      DropdownMenuItem(
                        value: client,
                        child: Text('${client.name} (${client.phone})'),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() {
                        _selectedClient = value;
                        if (_anonymousClient) {
                          _bottlesEmptyController.text =
                              _bottlesFullController.text;
                        }
                      });
                    }
                  },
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
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showCourierPicker(
                      context,
                      currentId: _courier?.id,
                    );
                    if (picked != null && mounted) {
                      setState(() => _courier = picked);
                    }
                  },
                  icon: const Icon(Icons.local_shipping_outlined, size: 18),
                  label: Text(
                    _courier == null
                        ? 'Entregador: por atribuir (opcional)'
                        : 'Entregador: ${_courier!.fullName}',
                  ),
                ),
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
  todas('Todas', null),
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
