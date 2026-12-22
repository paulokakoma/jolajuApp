import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/delivery.dart';
import '../widgets/courier_picker.dart';
import '../widgets/empty_state.dart';
import '../widgets/filter_bar.dart';
import '../widgets/segmented.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';
import '../widgets/status_chip.dart';
import 'order_edit.dart';

class DeliveriesScreen extends StatefulWidget {
  const DeliveriesScreen({
    super.key,
    this.initialQuery = '',
    required this.onDataChanged,
  });

  final String initialQuery;
  final VoidCallback onDataChanged;

  @override
  State<DeliveriesScreen> createState() => _DeliveriesScreenState();
}

class _DeliveriesScreenState extends State<DeliveriesScreen> {
  /// Estados com segmento próprio; os restantes ficam em "Outros estados".
  static const List<DeliveryStatus?> _mainStatuses = [
    null,
    DeliveryStatus.agendada,
    DeliveryStatus.emRota,
    DeliveryStatus.concluida,
    DeliveryStatus.falhada,
  ];

  late final TextEditingController _courierFilterController;
  DeliveryStatus? _statusFilter;
  List<Delivery> _deliveries = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _courierFilterController = TextEditingController(text: widget.initialQuery);
    _load();
  }

  @override
  void dispose() {
    _courierFilterController.dispose();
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
      final items = await context.read<AppDependencies>().deliveries.list(
        status: _statusFilter,
        courier: _courierFilterController.text,
      );
      if (!mounted) return;
      setState(() {
        _deliveries = items;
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

  /// Atribui ou troca o entregador. Devolve a entrega atualizada.
  /// A entrega faz parte da encomenda: edita-se e apaga-se com ela.
  Future<void> _edit(Delivery delivery) async {
    if (!await showEditOrderDialog(context, delivery.orderId) || !mounted) {
      return;
    }
    widget.onDataChanged();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Entrega ${delivery.code} guardada.')),
    );
  }

  Future<void> _delete(Delivery delivery) async {
    final deleted = await confirmDeleteOrder(
      context,
      orderId: delivery.orderId,
      code: delivery.code,
    );
    if (!deleted || !mounted) return;
    widget.onDataChanged();
    await context.read<AppDependencies>().sync.refreshCounts();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Entrega ${delivery.code} apagada.')),
    );
  }

  Future<Delivery?> _assignCourier(Delivery delivery) async {
    final courier = await showCourierPicker(
      context,
      currentId: delivery.courierId,
      title: 'Entregador para ${delivery.code}',
    );
    if (courier == null || !mounted) return null;
    try {
      final deps = context.read<AppDependencies>();
      final updated = await deps.deliveries.assignCourier(
        delivery,
        courierId: courier.id,
        courierName: courier.fullName,
      );
      widget.onDataChanged();
      await deps.sync.refreshCounts();
      await _load();
      if (!mounted) return updated;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${delivery.code} atribuída a ${courier.fullName}. '
            'Chega ao Entregador depois de sincronizar.',
          ),
        ),
      );
      return updated;
    } on AppException catch (exception) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(exception.message)));
      return null;
    }
  }

  /// Remarca para uma nova data, com motivo (fica no histórico da entrega).
  Future<void> _rescheduleDelivery(Delivery delivery) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
      helpText: 'Nova data para ${delivery.code}',
    );
    if (date == null || !mounted) return;
    final reasonCtrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const Text('Motivo da remarcação'),
        content: TextField(
          controller: reasonCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Motivo *',
            hintText: 'Ex.: cliente pediu para amanhã',
          ),
        ),
        actions: [
          OutlinedButton(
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
    final local = delivery.scheduledAt.toLocal();
    await _applyStatus(
      delivery,
      DeliveryStatus.remarcada,
      notes: reason,
      rescheduledFor: DateTime(
        date.year,
        date.month,
        date.day,
        local.hour,
        local.minute,
      ),
    );
  }

  /// Coloca em rota; sem entregador atribuído, pede-o primeiro.
  Future<void> _startDelivery(Delivery delivery) async {
    var current = delivery;
    if (current.courierId == null) {
      final assigned = await _assignCourier(current);
      if (assigned == null || !mounted) return;
      current = assigned;
    }
    await _applyStatus(current, DeliveryStatus.emRota);
  }

  Future<void> _completeDelivery(Delivery delivery) async {
    final price = await context.read<AppDependencies>().settings.bottlePrice();
    if (!mounted) return;
    final deliveredCtrl = TextEditingController(
      text: delivery.bottlesDelivered > 0
          ? '${delivery.bottlesDelivered}'
          : '1',
    );
    final collectedCtrl = TextEditingController(
      text: '${delivery.bottlesCollected}',
    );
    final amountCtrl = TextEditingController(
      text: delivery.amountCollected > 0
          ? delivery.amountCollected.toStringAsFixed(0)
          : (price *
                    (delivery.bottlesDelivered > 0
                        ? delivery.bottlesDelivered
                        : 1))
                .toStringAsFixed(0),
    );
    final notesCtrl = TextEditingController(text: delivery.notes ?? '');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        // Em janelas baixas o formulário faz scroll em vez de transbordar.
        scrollable: true,
        title: Text('Concluir entrega ${delivery.code}'),
        content: SizedBox(
          width: JolajuSizes.dialogSm,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: deliveredCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Garrafões entregues',
                ),
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextField(
                controller: collectedCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Vazios recolhidos',
                ),
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Valor recebido (AOA)',
                ),
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Observações'),
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Confirmar entrega'),
          ),
        ],
      ),
    );

    final delivered = int.tryParse(deliveredCtrl.text.trim()) ?? 0;
    final collected = int.tryParse(collectedCtrl.text.trim()) ?? 0;
    final amount =
        double.tryParse(amountCtrl.text.trim().replaceAll(',', '.')) ?? 0;
    final notes = notesCtrl.text.trim();
    deliveredCtrl.dispose();
    collectedCtrl.dispose();
    amountCtrl.dispose();
    notesCtrl.dispose();

    if (confirmed != true || !mounted) return;
    await _applyStatus(
      delivery,
      DeliveryStatus.concluida,
      bottlesDelivered: delivered,
      bottlesCollected: collected,
      amountCollected: amount,
      notes: notes.isEmpty ? null : notes,
    );
  }

  Future<void> _failDelivery(Delivery delivery) async {
    final reasonCtrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        // Em janelas baixas o formulário faz scroll em vez de transbordar.
        scrollable: true,
        title: Text('Registar falha — ${delivery.code}'),
        content: TextField(
          controller: reasonCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Motivo *',
            hintText: 'Ex.: Cliente ausente no momento da entrega',
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(reasonCtrl.text.trim()),
            child: const Text('Registar falha'),
          ),
        ],
      ),
    );
    reasonCtrl.dispose();
    if (reason == null || reason.isEmpty || !mounted) return;
    await _applyStatus(delivery, DeliveryStatus.falhada, notes: reason);
  }

  Future<void> _applyStatus(
    Delivery delivery,
    DeliveryStatus next, {
    int? bottlesDelivered,
    int? bottlesCollected,
    double? amountCollected,
    String? notes,
    String? courierName,
    DateTime? rescheduledFor,
  }) async {
    try {
      final deps = context.read<AppDependencies>();
      await deps.deliveries.changeStatus(
        delivery,
        next,
        bottlesDelivered: bottlesDelivered,
        bottlesCollected: bottlesCollected,
        amountCollected: amountCollected,
        notes: notes,
        courierName: courierName,
        rescheduledFor: rescheduledFor,
      );
      widget.onDataChanged();
      await deps.sync.refreshCounts();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Entrega ${delivery.code} atualizada para "${next.label}".',
          ),
        ),
      );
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
          FilterBar(
            leading: [
              Segmented<DeliveryStatus?>(
                semanticsLabel: 'Estado',
                // Com outro estado escolhido, nenhum segmento fica ativo.
                selected: _statusFilter,
                onChanged: (status) {
                  setState(() => _statusFilter = status);
                  _load();
                },
                options: [
                  const SegmentOption(null, 'Todas'),
                  for (final status in _mainStatuses.skip(1))
                    SegmentOption(status, status!.label),
                ],
              ),
              PopupMenuButton<DeliveryStatus>(
                tooltip: 'Outros estados',
                position: PopupMenuPosition.under,
                onSelected: (status) {
                  setState(() => _statusFilter = status);
                  _load();
                },
                itemBuilder: (_) => [
                  for (final status in DeliveryStatus.values)
                    if (!_mainStatuses.contains(status))
                      PopupMenuItem(value: status, child: Text(status.label)),
                ],
                child: FilterChipButton(
                  label: _mainStatuses.contains(_statusFilter)
                      ? 'Outros estados'
                      : _statusFilter!.label,
                  icon: Icons.tune_rounded,
                  active: !_mainStatuses.contains(_statusFilter),
                  hasMenu: true,
                  onPressed: null,
                ),
              ),
              SizedBox(
                width: 240,
                height: 36,
                child: TextField(
                  controller: _courierFilterController,
                  onChanged: (_) => _load(),
                  decoration: const InputDecoration(
                    hintText: 'Entregador',
                    isDense: true,
                    prefixIcon: Icon(Icons.person_outline_rounded, size: 18),
                  ),
                ),
              ),
            ],
            summary:
                '${_deliveries.length} ${_deliveries.length == 1 ? 'entrega' : 'entregas'}'
                ' · atualizado às ${Formats.time(DateTime.now())}',
          ),
          const SizedBox(height: JolajuSpacing.x2),

          Expanded(
            child: SectionCard(
              title: 'Entregas',
              subtitle: '${_deliveries.length} entrega(s) na lista',
              padding: EdgeInsets.zero,
              child: _loading
                  ? const TableSkeleton(columns: 7)
                  : _error != null
                  ? EmptyState(
                      icon: Icons.error_outline,
                      title: 'Erro ao carregar entregas',
                      message: _error!,
                      actionLabel: 'Tentar novamente',
                      actionIcon: Icons.refresh_rounded,
                      onAction: _load,
                    )
                  : _deliveries.isEmpty
                  ? const EmptyState(
                      icon: Icons.local_shipping_outlined,
                      title: 'Ainda não há entregas',
                      message: 'As entregas são geradas automaticamente ao criar uma encomenda.',
                    )
                  : SingleChildScrollView(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          columns: const [
                            DataColumn(label: Text('CÓDIGO')),
                            DataColumn(label: Text('CLIENTE')),
                            DataColumn(label: Text('ENTREGADOR')),
                            DataColumn(label: Text('AGENDADA')),
                            DataColumn(
                              numeric: true,
                              label: Text('ENTREGUES / VAZIOS'),
                            ),
                            DataColumn(
                              numeric: true,
                              label: Text('RECEBIDO (AOA)'),
                            ),
                            DataColumn(label: Text('ESTADO')),
                            DataColumn(label: Text('SINCRONIZAÇÃO')),
                            DataColumn(label: Text('AÇÕES')),
                          ],
                          rows: [
                            for (final delivery in _deliveries)
                              DataRow(
                                cells: [
                                  DataCell(
                                    Text(
                                      delivery.code,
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
                                          delivery.clientName,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                                color: tokens.textStrong,
                                              ),
                                        ),
                                        Text(
                                          delivery.clientPhone,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      delivery.courierName.isEmpty
                                          ? 'Por atribuir'
                                          : delivery.courierName,
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      Formats.dateTime(delivery.scheduledAt),
                                      style: const TextStyle(
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    Text(
                                      '${delivery.bottlesDelivered} / ${delivery.bottlesCollected}',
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
                                        delivery.amountCollected,
                                        withSymbol: false,
                                      ),
                                      style: const TextStyle(
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                  DataCell(
                                    _DeliveryStatusChip(
                                      status: delivery.status,
                                      deadline: delivery.deadline,
                                    ),
                                  ),
                                  DataCell(
                                    SyncStatusChip(
                                      syncStatus: delivery.syncStatus,
                                    ),
                                  ),
                                  DataCell(
                                    _DeliveryActionButtons(
                                      delivery: delivery,
                                      onAssign: () => _assignCourier(delivery),
                                      onStart: () => _startDelivery(delivery),
                                      onComplete: () =>
                                          _completeDelivery(delivery),
                                      onFail: () => _failDelivery(delivery),
                                      onReschedule: () =>
                                          _rescheduleDelivery(delivery),
                                      onEdit: () => _edit(delivery),
                                      onDelete: () => _delete(delivery),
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

class _DeliveryStatusChip extends StatelessWidget {
  const _DeliveryStatusChip({required this.status, required this.deadline});

  final DeliveryStatus status;
  final DeliveryDeadline deadline;

  @override
  Widget build(BuildContext context) {
    // Pendentes fora do prazo destacam-se do estado normal.
    if (deadline == DeliveryDeadline.expired) {
      return const StatusChip(
        label: 'Expirada',
        tone: SemanticTone.danger,
        icon: Icons.event_busy_outlined,
      );
    }
    if (deadline == DeliveryDeadline.expiring) {
      return const StatusChip(
        label: 'A expirar',
        tone: SemanticTone.warning,
        icon: Icons.alarm_rounded,
      );
    }
    final (tone, icon) = switch (status) {
      DeliveryStatus.agendada => (SemanticTone.warning, Icons.schedule),
      DeliveryStatus.emRota => (
        SemanticTone.aqua,
        Icons.local_shipping_outlined,
      ),
      DeliveryStatus.concluida => (
        SemanticTone.success,
        Icons.check_circle_outline,
      ),
      DeliveryStatus.falhada => (SemanticTone.danger, Icons.error_outline),
      DeliveryStatus.remarcada => (SemanticTone.info, Icons.event_repeat),
      DeliveryStatus.parcial => (SemanticTone.warning, Icons.rule),
      DeliveryStatus.cancelada => (SemanticTone.neutral, Icons.cancel_outlined),
    };
    return StatusChip(label: status.label, tone: tone, icon: icon);
  }
}

class _DeliveryActionButtons extends StatelessWidget {
  const _DeliveryActionButtons({
    required this.delivery,
    required this.onAssign,
    required this.onStart,
    required this.onComplete,
    required this.onFail,
    required this.onReschedule,
    required this.onEdit,
    required this.onDelete,
  });

  final Delivery delivery;
  final VoidCallback onAssign;
  final VoidCallback onStart;
  final VoidCallback onComplete;
  final VoidCallback onFail;
  final VoidCallback onReschedule;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final assign = TextButton(
      onPressed: onAssign,
      child: Text(delivery.courierId == null ? 'Atribuir' : 'Trocar'),
    );
    final actions = switch (delivery.status) {
      DeliveryStatus.agendada => [
        assign,
        TextButton(onPressed: onStart, child: const Text('Iniciar rota')),
      ],
      DeliveryStatus.emRota => [
        assign,
        TextButton(onPressed: onComplete, child: const Text('Concluir')),
        TextButton(onPressed: onFail, child: const Text('Falhar')),
      ],
      DeliveryStatus.falhada => [
        TextButton(onPressed: onReschedule, child: const Text('Remarcar')),
      ],
      DeliveryStatus.remarcada => [
        assign,
        TextButton(onPressed: onStart, child: const Text('Reiniciar')),
      ],
      DeliveryStatus.concluida ||
      DeliveryStatus.parcial ||
      DeliveryStatus.cancelada => const <Widget>[],
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ...actions,
        TextButton(onPressed: onEdit, child: const Text('Editar')),
        TextButton(
          onPressed: onDelete,
          style: TextButton.styleFrom(foregroundColor: JolajuColors.danger),
          child: const Text('Apagar'),
        ),
      ],
    );
  }
}
