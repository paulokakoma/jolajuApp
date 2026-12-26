import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/finance.dart';
import '../../data/repositories/finance_repository.dart';
import '../widgets/pager.dart';
import '../widgets/item_details.dart';
import 'detail_parts.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/kpi_card.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';
import '../widgets/table_scroll.dart';
import '../widgets/status_chip.dart';

/// Diálogo de pagamento de uma conta a pagar. Devolve `true` se foi registado.
Future<bool> showPayPayableDialog(BuildContext context, Payable payable) async {
  final amountCtrl = TextEditingController(
    text: payable.outstanding.toStringAsFixed(0),
  );
  final referenceCtrl = TextEditingController();
  final notesCtrl = TextEditingController();
  var method = PaymentMethod.transferencia;
  String? dialogError;

  final paid = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        // Em janelas baixas o formulário faz scroll em vez de transbordar.
        scrollable: true,
        title: Text('Pagar conta — ${payable.name}'),
        content: SizedBox(
          width: JolajuSizes.dialogSm,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Em falta: ${Formats.money(payable.outstanding)}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: JolajuSpacing.x3),
              if (dialogError != null) ...[
                Text(
                  dialogError!,
                  style: TextStyle(color: JolajuTokens.of(context).danger),
                ),
                const SizedBox(height: JolajuSpacing.x3),
              ],
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Valor (AOA) *'),
              ),
              const SizedBox(height: JolajuSpacing.x3),
              DropdownButtonFormField<PaymentMethod>(
                initialValue: method,
                decoration: const InputDecoration(labelText: 'Método'),
                items: [
                  for (final m in PaymentMethod.values)
                    DropdownMenuItem(value: m, child: Text(m.label)),
                ],
                onChanged: (value) {
                  if (value != null) setDialogState(() => method = value);
                },
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextField(
                controller: referenceCtrl,
                decoration: const InputDecoration(
                  labelText: 'Referência (opcional)',
                ),
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextField(
                controller: notesCtrl,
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
            onPressed: () async {
              final amount =
                  double.tryParse(
                    amountCtrl.text.trim().replaceAll(',', '.'),
                  ) ??
                  0;
              try {
                final deps = context.read<AppDependencies>();
                await deps.finance.payPayable(
                  payable: payable,
                  amount: amount,
                  paymentMethod: method,
                  responsible: deps.auth.displayName,
                  reference: referenceCtrl.text,
                  notes: notesCtrl.text,
                );
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop(true);
                }
              } on AppException catch (exception) {
                setDialogState(() => dialogError = exception.message);
              }
            },
            child: const Text('Registar pagamento'),
          ),
        ],
      ),
    ),
  );

  amountCtrl.dispose();
  referenceCtrl.dispose();
  notesCtrl.dispose();
  return paid == true;
}

/// Diálogo de registo de entrada/saída. Devolve `true` se foi registado.
Future<bool> showAddMovementDialog(BuildContext context) async {
  final created = await showDialog<bool>(
    context: context,
    builder: (_) => const _AddMovementDialog(),
  );
  return created == true;
}

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key, required this.onDataChanged});

  final VoidCallback onDataChanged;

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  MovementType? _movementFilter;
  bool _onlyOpenPayables = false;
  FinanceSummary _month = const FinanceSummary(income: 0, expense: 0);
  int _overdueCount = 0;
  double _pendingTotal = 0;
  List<FinanceMovement> _movements = const [];
  List<Payable> _payables = const [];
  bool _loading = true;
  String? _error;

  /// Detalhes abertos (sobrevivem à recriação do ecrã na sincronização).
  static String? _openMovement;
  static String? _openPayable;
  int _pMov = 0;
  int _pPay = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // O ecrã pode ter sido recriado (dados alterados) antes de carregar.
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = context.read<AppDependencies>().finance;
      final month = await repo.monthSummary();
      final overdue = await repo.overdueCount();
      final pending = await repo.pendingTotal();
      final movements = await repo.movements(type: _movementFilter);
      final payables = await repo.payables(onlyOpen: _onlyOpenPayables);
      if (!mounted) return;
      setState(() {
        _month = month;
        _overdueCount = overdue;
        _pendingTotal = pending;
        _movements = movements;
        _payables = payables;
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

  Future<void> _openAddMovementDialog() async {
    final created = await showAddMovementDialog(context);
    if (created && mounted) {
      widget.onDataChanged();
      await context.read<AppDependencies>().sync.refreshCounts();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Movimento registado localmente. Será sincronizado quando houver ligação.',
          ),
        ),
      );
    }
  }

  Future<void> _openAddPayableDialog() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => const _CreatePayableDialog(),
    );
    if (created == true && mounted) {
      widget.onDataChanged();
      await context.read<AppDependencies>().sync.refreshCounts();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Conta a pagar registada localmente.')),
      );
    }
  }

  Future<void> _afterChange(String message) async {
    widget.onDataChanged();
    await context.read<AppDependencies>().sync.refreshCounts();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editMovement(FinanceMovement m) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _AddMovementDialog(editing: m),
    );
    if (saved == true && mounted) await _afterChange('Movimento guardado.');
  }

  Future<void> _deleteMovement(FinanceMovement m) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Apagar este movimento?',
      message:
          '${m.description} (${Formats.money(m.amount)}) deixa de contar no '
          'saldo.',
      confirmLabel: 'Apagar movimento',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await context.read<AppDependencies>().finance.deleteMovement(m);
    if (mounted) await _afterChange('Movimento apagado.');
  }

  Future<void> _editPayable(Payable p) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _CreatePayableDialog(editing: p),
    );
    if (saved == true && mounted) await _afterChange('Conta a pagar guardada.');
  }

  Future<void> _deletePayable(Payable p) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Apagar a conta ${p.name}?',
      message:
          'A conta e os vencimentos dela deixam de existir. Os pagamentos já '
          'feitos ficam nos movimentos.',
      confirmLabel: 'Apagar conta',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await context.read<AppDependencies>().finance.deletePayable(p);
    if (mounted) await _afterChange('Conta a pagar apagada.');
  }

  Future<void> _openPayDialog(Payable payable) async {
    final paid = await showPayPayableDialog(context, payable);

    if (paid && mounted) {
      widget.onDataChanged();
      await context.read<AppDependencies>().sync.refreshCounts();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pagamento registado como saída financeira.'),
        ),
      );
    }
  }

  Widget? _details() {
    final m = _movements.where((m) => m.id == _openMovement).firstOrNull;
    if (m != null) {
      void back() => setState(() => _openMovement = null);
      return ItemDetails(
        backLabel: 'Movimentos',
        onBack: back,
        title: '${m.isEntrada ? '+' : '−'}${Formats.money(m.amount)}',
        subtitle: m.description,
        status: StatusChip(
          label: m.type.label,
          tone: m.isEntrada ? SemanticTone.success : SemanticTone.danger,
        ),
        actions: [
          ItemAction(
            label: 'Editar',
            icon: Icons.edit_outlined,
            onPressed: () => _editMovement(m),
          ),
          ItemAction(
            label: 'Apagar',
            icon: Icons.delete_outline_rounded,
            destructive: true,
            onPressed: () async {
              await _deleteMovement(m);
              if (mounted && !_movements.any((x) => x.id == m.id)) back();
            },
          ),
        ],
        fields: [
          ('Data e hora', Formats.dateTime(m.occurredAt)),
          ('Categoria', m.category),
          ('Método', m.paymentMethod.label),
          ('Responsável', m.responsible),
          ('Descrição', m.description),
        ],
      );
    }
    final p = _payables.where((p) => p.id == _openPayable).firstOrNull;
    if (p != null) {
      void back() => setState(() => _openPayable = null);
      final open =
          p.status != PayableStatus.paga && p.status != PayableStatus.cancelada;
      return ItemDetails(
        backLabel: 'Contas a pagar',
        onBack: back,
        title: p.name,
        subtitle: '${p.payee} · vence a ${Formats.date(p.dueDate)}',
        status: _PayableChip(status: p.effectiveStatus),
        actions: [
          ItemAction(
            label: 'Pagar',
            icon: Icons.payments_outlined,
            primary: true,
            onPressed: open ? () => _openPayDialog(p) : null,
          ),
          ItemAction(
            label: 'Editar',
            icon: Icons.edit_outlined,
            onPressed: () => _editPayable(p),
          ),
          ItemAction(
            label: 'Apagar',
            icon: Icons.delete_outline_rounded,
            destructive: true,
            onPressed: () async {
              await _deletePayable(p);
              if (mounted && !_payables.any((x) => x.id == p.id)) back();
            },
          ),
        ],
        stats: [
          DetailStat(
            label: 'Previsto',
            value: Formats.money(p.estimatedAmount, withSymbol: false),
            unit: 'AOA',
          ),
          DetailStat(
            label: 'Em falta',
            value: Formats.money(p.outstanding, withSymbol: false),
            unit: 'AOA',
          ),
        ],
        fields: [
          ('Beneficiário', p.payee),
          ('Tipo', p.payableType.label),
          ('Vencimento', Formats.date(p.dueDate)),
        ],
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final details = _loading ? null : _details();
    if (details != null) return details;

    return DefaultTabController(
      length: 2,
      child: Padding(
        padding: const EdgeInsets.all(JolajuSpacing.x8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: KpiCard(
                    title: 'Entradas do mês',
                    value: Formats.money(_month.income),
                    icon: Icons.arrow_downward_rounded,
                    accentColor: tokens.success,
                    containerColor: tokens.successContainer,
                  ),
                ),
                const SizedBox(width: JolajuSpacing.x4),
                Expanded(
                  child: KpiCard(
                    title: 'Saídas do mês',
                    value: Formats.money(_month.expense),
                    icon: Icons.arrow_upward_rounded,
                    accentColor: tokens.danger,
                    containerColor: tokens.dangerContainer,
                  ),
                ),
                const SizedBox(width: JolajuSpacing.x4),
                Expanded(
                  child: KpiCard(
                    title: 'Saldo do mês',
                    value: Formats.money(_month.balance),
                    icon: Icons.account_balance_wallet_outlined,
                    accentColor: _month.balance >= 0
                        ? tokens.success
                        : tokens.danger,
                    containerColor: _month.balance >= 0
                        ? tokens.successContainer
                        : tokens.dangerContainer,
                  ),
                ),
                const SizedBox(width: JolajuSpacing.x4),
                Expanded(
                  child: KpiCard(
                    title: 'Contas a pagar em aberto',
                    value: Formats.money(_pendingTotal),
                    subtitle: _overdueCount > 0
                        ? '$_overdueCount vencida(s)'
                        : 'Sem contas vencidas',
                    icon: Icons.event_note_outlined,
                    accentColor: _overdueCount > 0
                        ? tokens.danger
                        : tokens.warning,
                    containerColor: _overdueCount > 0
                        ? tokens.dangerContainer
                        : tokens.warningContainer,
                  ),
                ),
              ],
            ),
            const SizedBox(height: JolajuSpacing.x5),

            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: const SizedBox(
                      width: 300,
                      child: TabBar(
                        tabs: [
                          Tab(text: 'Movimentos'),
                          Tab(text: 'Contas a pagar'),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: JolajuSpacing.x3),
                OutlinedButton.icon(
                  onPressed: _openAddPayableDialog,
                  icon: const Icon(Icons.event_note_outlined, size: 18),
                  label: const Text('Nova conta a pagar'),
                ),
                const SizedBox(width: JolajuSpacing.x3),
                FilledButton.icon(
                  onPressed: _openAddMovementDialog,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Registar movimento'),
                ),
              ],
            ),
            const SizedBox(height: JolajuSpacing.x4),

            Expanded(
              child: _loading
                  ? const TableSkeleton(columns: 6)
                  : _error != null
                  ? EmptyState(
                      icon: Icons.error_outline,
                      title: 'Erro ao carregar dados financeiros',
                      message: _error!,
                      actionLabel: 'Tentar novamente',
                      actionIcon: Icons.refresh_rounded,
                      onAction: _load,
                    )
                  : TabBarView(
                      children: [
                        // Tab 1: Movimentos
                        SectionCard(
                          title: 'Entradas e saídas',
                          trailing: Wrap(
                            spacing: JolajuSpacing.x2,
                            children: [
                              ChoiceChip(
                                label: const Text('Todos'),
                                selected: _movementFilter == null,
                                onSelected: (_) {
                                  setState(() => _movementFilter = null);
                                  _load();
                                },
                              ),
                              for (final type in MovementType.values)
                                ChoiceChip(
                                  label: Text(type.label),
                                  selected: _movementFilter == type,
                                  onSelected: (_) {
                                    setState(() => _movementFilter = type);
                                    _load();
                                  },
                                ),
                            ],
                          ),
                          padding: EdgeInsets.zero,
                          child: _movements.isEmpty
                              ? EmptyState(
                                  icon: Icons.account_balance_wallet_outlined,
                                  title: 'Ainda não há movimentos',
                                  message: 'Registe entradas de vendas ou saídas operacionais.',
                                  actionLabel: 'Registar movimento',
                                  onAction: _openAddMovementDialog,
                                )
                              : PagedTable(
                                  total: _movements.length,
                                  page: _pMov,
                                  onPage: (p) => setState(() => _pMov = p),
                                  table: TableScroll(
                                    child: DataTable(
                                      showCheckboxColumn: false,
                                      columns: const [
                                        DataColumn(label: Text('DATA/HORA')),
                                        DataColumn(label: Text('TIPO')),
                                        DataColumn(label: Text('CATEGORIA')),
                                        DataColumn(label: Text('DESCRIÇÃO')),
                                        DataColumn(label: Text('MÉTODO')),
                                        DataColumn(
                                          numeric: true,
                                          label: Text('VALOR (AOA)'),
                                        ),
                                        DataColumn(label: Text('RESPONSÁVEL')),
                                        DataColumn(
                                          label: Text('SINCRONIZAÇÃO'),
                                        ),
                                      ],
                                      rows: [
                                        for (final m in pageOf(
                                          _movements,
                                          _pMov,
                                        ))
                                          detailsRow(
                                            onOpen: () => setState(
                                              () => _openMovement = m.id,
                                            ),
                                            cells: [
                                              DataCell(
                                                Text(
                                                  Formats.dateTime(
                                                    m.occurredAt,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                StatusChip(
                                                  label: m.type.label,
                                                  tone: m.isEntrada
                                                      ? SemanticTone.success
                                                      : SemanticTone.danger,
                                                  icon: m.isEntrada
                                                      ? Icons.arrow_downward
                                                      : Icons.arrow_upward,
                                                ),
                                              ),
                                              DataCell(Text(m.category)),
                                              DataCell(
                                                ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                        maxWidth: 240,
                                                      ),
                                                  child: Text(
                                                    m.description,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                Text(m.paymentMethod.label),
                                              ),
                                              DataCell(
                                                Text(
                                                  '${m.isEntrada ? '+' : '−'}${Formats.money(m.amount, withSymbol: false)}',
                                                  style: theme
                                                      .textTheme
                                                      .titleSmall
                                                      ?.copyWith(
                                                        color: m.isEntrada
                                                            ? tokens.success
                                                            : tokens.danger,
                                                        fontFeatures: const [
                                                          FontFeature.tabularFigures(),
                                                        ],
                                                      ),
                                                ),
                                              ),
                                              DataCell(Text(m.responsible)),
                                              DataCell(
                                                SyncStatusChip(
                                                  syncStatus: m.syncStatus,
                                                ),
                                              ),
                                            ],
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                        ),

                        // Tab 2: Contas a pagar
                        SectionCard(
                          title: 'Contas a pagar',
                          trailing: FilterChip(
                            label: const Text('Apenas em aberto'),
                            selected: _onlyOpenPayables,
                            onSelected: (selected) {
                              setState(() => _onlyOpenPayables = selected);
                              _load();
                            },
                          ),
                          padding: EdgeInsets.zero,
                          child: _payables.isEmpty
                              ? EmptyState(
                                  icon: Icons.event_note_outlined,
                                  title: 'Ainda não há contas a pagar',
                                  message: 'Registe obrigações pontuais, fixas ou variáveis para acompanhar vencimentos.',
                                  actionLabel: 'Nova conta a pagar',
                                  onAction: _openAddPayableDialog,
                                )
                              : PagedTable(
                                  total: _payables.length,
                                  page: _pPay,
                                  onPage: (p) => setState(() => _pPay = p),
                                  table: TableScroll(
                                    child: DataTable(
                                      showCheckboxColumn: false,
                                      columns: const [
                                        DataColumn(label: Text('CONTA')),
                                        DataColumn(label: Text('BENEFICIÁRIO')),
                                        DataColumn(label: Text('TIPO')),
                                        DataColumn(label: Text('VENCIMENTO')),
                                        DataColumn(
                                          numeric: true,
                                          label: Text('PREVISTO (AOA)'),
                                        ),
                                        DataColumn(
                                          numeric: true,
                                          label: Text('EM FALTA (AOA)'),
                                        ),
                                        DataColumn(label: Text('ESTADO')),
                                      ],
                                      rows: [
                                        for (final p in pageOf(
                                          _payables,
                                          _pPay,
                                        ))
                                          detailsRow(
                                            onOpen: () => setState(
                                              () => _openPayable = p.id,
                                            ),
                                            cells: [
                                              DataCell(
                                                Text(
                                                  p.name,
                                                  style: theme
                                                      .textTheme
                                                      .titleSmall,
                                                ),
                                              ),
                                              DataCell(Text(p.payee)),
                                              DataCell(
                                                Text(p.payableType.label),
                                              ),
                                              DataCell(
                                                Text(Formats.date(p.dueDate)),
                                              ),
                                              DataCell(
                                                Text(
                                                  Formats.money(
                                                    p.estimatedAmount,
                                                    withSymbol: false,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  Formats.money(
                                                    p.outstanding,
                                                    withSymbol: false,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                _PayableChip(
                                                  status: p.effectiveStatus,
                                                ),
                                              ),
                                            ],
                                          ),
                                      ],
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
    );
  }
}

class _PayableChip extends StatelessWidget {
  const _PayableChip({required this.status});

  final PayableStatus status;

  @override
  Widget build(BuildContext context) {
    final (tone, icon) = switch (status) {
      PayableStatus.pendente => (
        SemanticTone.neutral,
        Icons.event_note_outlined,
      ),
      PayableStatus.aVencer => (
        SemanticTone.warning,
        Icons.notifications_active_outlined,
      ),
      PayableStatus.vencida => (
        SemanticTone.danger,
        Icons.warning_amber_rounded,
      ),
      PayableStatus.paga => (SemanticTone.success, Icons.check_circle_outline),
      PayableStatus.cancelada => (SemanticTone.neutral, Icons.cancel_outlined),
    };
    return StatusChip(label: status.label, tone: tone, icon: icon);
  }
}

class _AddMovementDialog extends StatefulWidget {
  const _AddMovementDialog({this.editing});

  /// Movimento a corrigir; `null` regista um novo.
  final FinanceMovement? editing;

  @override
  State<_AddMovementDialog> createState() => _AddMovementDialogState();
}

class _AddMovementDialogState extends State<_AddMovementDialog> {
  final _formKey = GlobalKey<FormState>();
  MovementType _type = MovementType.entrada;
  PaymentMethod _method = PaymentMethod.dinheiro;
  final _amountCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController(text: 'Venda de água');
  final _descriptionCtrl = TextEditingController();
  final _referenceCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final m = widget.editing;
    if (m != null) {
      _type = m.type;
      _method = m.paymentMethod;
      _amountCtrl.text = m.amount.toStringAsFixed(0);
      _categoryCtrl.text = m.category;
      _descriptionCtrl.text = m.description;
      _referenceCtrl.text = m.reference ?? '';
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _categoryCtrl.dispose();
    _descriptionCtrl.dispose();
    _referenceCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final deps = context.read<AppDependencies>();
      final amount =
          double.tryParse(_amountCtrl.text.trim().replaceAll(',', '.')) ?? 0;
      final editing = widget.editing;
      if (editing != null) {
        await deps.finance.updateMovement(
          editing,
          amount: amount,
          category: _categoryCtrl.text,
          description: _descriptionCtrl.text,
          paymentMethod: _method,
          occurredAt: editing.occurredAt,
          reference: _referenceCtrl.text,
        );
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      await deps.finance.addMovement(
        type: _type,
        amount: amount,
        category: _categoryCtrl.text.trim(),
        description: _descriptionCtrl.text.trim(),
        paymentMethod: _method,
        responsible: context.read<AuthController>().displayName,
        reference: _referenceCtrl.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AppException catch (exception) {
      setState(() {
        _error = exception.message;
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    return AlertDialog(
      // Em janelas baixas o formulário faz scroll em vez de transbordar.
      scrollable: true,
      title: Text(
        widget.editing == null
            ? 'Registar movimento financeiro'
            : 'Editar movimento',
      ),
      content: SizedBox(
        width: JolajuSizes.dialogMd,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                Text(_error!, style: TextStyle(color: tokens.danger)),
                const SizedBox(height: JolajuSpacing.x3),
              ],
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<MovementType>(
                      initialValue: _type,
                      decoration: const InputDecoration(labelText: 'Tipo'),
                      items: [
                        for (final t in MovementType.values)
                          DropdownMenuItem(value: t, child: Text(t.label)),
                      ],
                      onChanged: widget.editing != null
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() {
                                  _type = value;
                                  if (_type == MovementType.saida &&
                                      _categoryCtrl.text == 'Venda de água') {
                                    _categoryCtrl.text = 'Combustível';
                                  } else if (_type == MovementType.entrada &&
                                      _categoryCtrl.text == 'Combustível') {
                                    _categoryCtrl.text = 'Venda de água';
                                  }
                                });
                              }
                            },
                    ),
                  ),
                  const SizedBox(width: JolajuSpacing.x3),
                  Expanded(
                    child: TextFormField(
                      controller: _amountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Valor (AOA) *',
                      ),
                      validator: (v) {
                        final n =
                            double.tryParse(
                              (v ?? '').trim().replaceAll(',', '.'),
                            ) ??
                            0;
                        if (n <= 0) return 'Indique um valor positivo.';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: JolajuSpacing.x3),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _categoryCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Categoria *',
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Indique a categoria.'
                          : null,
                    ),
                  ),
                  const SizedBox(width: JolajuSpacing.x3),
                  Expanded(
                    child: DropdownButtonFormField<PaymentMethod>(
                      initialValue: _method,
                      decoration: const InputDecoration(labelText: 'Método'),
                      items: [
                        for (final m in PaymentMethod.values)
                          DropdownMenuItem(value: m, child: Text(m.label)),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _method = value);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextFormField(
                controller: _descriptionCtrl,
                decoration: const InputDecoration(labelText: 'Descrição *'),
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Indique a descrição.'
                    : null,
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextFormField(
                controller: _referenceCtrl,
                decoration: const InputDecoration(
                  labelText: 'Referência (opcional)',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(_saving ? 'A guardar...' : 'Guardar movimento'),
        ),
      ],
    );
  }
}

class _CreatePayableDialog extends StatefulWidget {
  const _CreatePayableDialog({this.editing});

  /// Conta a corrigir; `null` cria uma nova.
  final Payable? editing;

  @override
  State<_CreatePayableDialog> createState() => _CreatePayableDialogState();
}

class _CreatePayableDialogState extends State<_CreatePayableDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _payeeCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController(text: 'Operação');
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  PayableType _type = PayableType.fixa;
  DateTime _dueDate = DateTime.now().add(const Duration(days: 7));
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final p = widget.editing;
    if (p != null) {
      _nameCtrl.text = p.name;
      _payeeCtrl.text = p.payee;
      _categoryCtrl.text = p.category;
      _amountCtrl.text = p.estimatedAmount.toStringAsFixed(0);
      _notesCtrl.text = p.notes ?? '';
      _type = p.payableType;
      _dueDate = p.dueDate.toLocal();
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _payeeCtrl.dispose();
    _categoryCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
    );
    if (picked != null && mounted) setState(() => _dueDate = picked);
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final amount =
          double.tryParse(_amountCtrl.text.trim().replaceAll(',', '.')) ?? 0;
      final editing = widget.editing;
      if (editing != null) {
        await context.read<AppDependencies>().finance.updatePayable(
          editing,
          name: _nameCtrl.text,
          payee: _payeeCtrl.text,
          estimatedAmount: amount,
          dueDate: _dueDate,
          notes: _notesCtrl.text,
        );
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      await context.read<AppDependencies>().finance.createPayable(
        name: _nameCtrl.text,
        payee: _payeeCtrl.text,
        category: _categoryCtrl.text,
        payableType: _type,
        estimatedAmount: amount,
        dueDate: _dueDate,
        notes: _notesCtrl.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AppException catch (exception) {
      setState(() {
        _error = exception.message;
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    return AlertDialog(
      // Em janelas baixas o formulário faz scroll em vez de transbordar.
      scrollable: true,
      title: Text(
        widget.editing == null ? 'Nova conta a pagar' : 'Editar conta a pagar',
      ),
      content: SizedBox(
        width: JolajuSizes.dialogMd,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                Text(_error!, style: TextStyle(color: tokens.danger)),
                const SizedBox(height: JolajuSpacing.x3),
              ],
              TextFormField(
                controller: _nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Nome da conta *',
                  hintText: 'Ex.: Renda do armazém',
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Campo obrigatório.' : null,
              ),
              const SizedBox(height: JolajuSpacing.x3),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _payeeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Beneficiário *',
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Campo obrigatório.'
                          : null,
                    ),
                  ),
                  const SizedBox(width: JolajuSpacing.x3),
                  Expanded(
                    child: TextFormField(
                      controller: _categoryCtrl,
                      enabled: widget.editing == null,
                      decoration: const InputDecoration(labelText: 'Categoria'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: JolajuSpacing.x3),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<PayableType>(
                      initialValue: _type,
                      decoration: const InputDecoration(labelText: 'Tipo'),
                      items: [
                        for (final t in PayableType.values)
                          DropdownMenuItem(value: t, child: Text(t.label)),
                      ],
                      onChanged: widget.editing != null
                          ? null
                          : (value) {
                              if (value != null) setState(() => _type = value);
                            },
                    ),
                  ),
                  const SizedBox(width: JolajuSpacing.x3),
                  Expanded(
                    child: TextFormField(
                      controller: _amountCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Valor previsto (AOA) *',
                      ),
                      validator: (v) {
                        final n =
                            double.tryParse(
                              (v ?? '').trim().replaceAll(',', '.'),
                            ) ??
                            0;
                        if (n <= 0) return 'Indique um valor positivo.';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: JolajuSpacing.x3),
              OutlinedButton.icon(
                onPressed: _pickDueDate,
                icon: const Icon(Icons.event_outlined, size: 18),
                label: Text('Data de vencimento: ${Formats.date(_dueDate)}'),
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Observações'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: Text(
            _saving
                ? 'A guardar...'
                : (widget.editing == null
                      ? 'Criar conta'
                      : 'Guardar alterações'),
          ),
        ),
      ],
    );
  }
}
