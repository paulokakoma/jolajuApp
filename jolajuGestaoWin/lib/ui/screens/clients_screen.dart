import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/client.dart';
import '../../data/models/finance.dart';
import '../../data/repositories/client_repository.dart';
import '../widgets/pager.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_card.dart';
import 'client_details_screen.dart';
import '../widgets/skeleton.dart';
import '../widgets/status_chip.dart';

/// Diálogo de novo cliente. Devolve o cliente criado, ou `null`.
Future<Client?> showCreateClientDialog(BuildContext context) {
  return showDialog<Client>(
    context: context,
    builder: (_) => const _CreateClientDialog(),
  );
}

/// Diálogo para alterar os dados de [client]. Devolve o cliente alterado.
Future<Client?> showEditClientDialog(BuildContext context, Client client) {
  return showDialog<Client>(
    context: context,
    builder: (_) => _CreateClientDialog(editing: client),
  );
}

class ClientsScreen extends StatefulWidget {
  const ClientsScreen({
    super.key,
    this.initialQuery = '',
    required this.onDataChanged,
  });

  final String initialQuery;
  final VoidCallback onDataChanged;

  @override
  State<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends State<ClientsScreen> {
  int _page = 0;

  /// Seleção para apagar vários clientes de uma vez.
  bool _selecting = false;
  Set<String> _selected = {};

  Future<void> _deleteSelected() async {
    final chosen = [
      for (final c in _clients)
        if (_selected.contains(c.id)) c,
    ];
    if (chosen.isEmpty) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Apagar ${chosen.length} clientes?',
      message:
          'Os clientes saem da lista e as encomendas e entregas por fazer '
          'deles também. As entregas feitas e os pagamentos ficam no '
          'histórico.',
      confirmLabel: 'Apagar ${chosen.length} clientes',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final deps = context.read<AppDependencies>();
    for (final c in chosen) {
      await deps.clients.deleteLocal(c);
    }
    if (!mounted) return;
    setState(() {
      _selecting = false;
      _selected = {};
    });
    widget.onDataChanged();
    await _load();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${chosen.length} clientes apagados.')),
      );
    }
  }

  late final TextEditingController _searchController;
  ClientStatus? _statusFilter;
  List<Client> _clients = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialQuery);
    _load();
  }

  @override
  void didUpdateWidget(covariant ClientsScreen oldWidget) {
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
      final items = await deps.clients.list(
        query: _searchController.text,
        status: _statusFilter,
      );
      if (!mounted) return;
      setState(() {
        _clients = items;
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
    final created = await showCreateClientDialog(context);
    if (created == null || !mounted) return;
    widget.onDataChanged();
    await context.read<AppDependencies>().sync.refreshCounts();
    await _load();
  }

  /// Cliente aberto na página de detalhes (dentro deste ecrã).
  Client? _opened;

  void _openDetails(Client client) => setState(() => _opened = client);

  @override
  Widget build(BuildContext context) {
    final opened = _opened;
    if (opened != null) {
      return ClientDetailsScreen(
        clientId: opened.id,
        onDataChanged: widget.onDataChanged,
        onBack: () {
          setState(() => _opened = null);
          _load();
        },
      );
    }
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);

    return Padding(
      padding: const EdgeInsets.all(JolajuSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Barra de filtros e ação principal
          Row(
            children: [
              SizedBox(
                width: 300,
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => _load(),
                  decoration: InputDecoration(
                    hintText: 'Pesquisar por nome, telefone, código...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Limpar',
                            onPressed: () {
                              _searchController.clear();
                              _load();
                            },
                            icon: const Icon(Icons.close, size: 16),
                          ),
                  ),
                ),
              ),
              const SizedBox(width: JolajuSpacing.x4),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Todos'),
                        selected: _statusFilter == null,
                        onSelected: (_) {
                          setState(() => _statusFilter = null);
                          _load();
                        },
                      ),
                      const SizedBox(width: JolajuSpacing.x2),
                      for (final status in ClientStatus.values) ...[
                        ChoiceChip(
                          label: Text(status.label),
                          selected: _statusFilter == status,
                          onSelected: (_) {
                            setState(() => _statusFilter = status);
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
              if (_selecting) ...[
                FilledButton.tonalIcon(
                  onPressed: _selected.isEmpty ? null : _deleteSelected,
                  style: FilledButton.styleFrom(
                    foregroundColor: JolajuColors.danger,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: Text(
                    _selected.isEmpty
                        ? 'Apagar selecionados'
                        : 'Apagar ${_selected.length}',
                  ),
                ),
                const SizedBox(width: JolajuSpacing.x2),
              ],
              OutlinedButton.icon(
                onPressed: _clients.isEmpty
                    ? null
                    : () => setState(() {
                        _selecting = !_selecting;
                        _selected = {};
                      }),
                icon: Icon(
                  _selecting ? Icons.check_rounded : Icons.checklist_rounded,
                  size: 18,
                ),
                label: Text(_selecting ? 'Concluído' : 'Selecionar'),
              ),
              const SizedBox(width: JolajuSpacing.x2),
              FilledButton.icon(
                onPressed: _openCreateDialog,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Novo cliente'),
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x5),

          Expanded(
            child: SectionCard(
              title: 'Lista de clientes',
              subtitle: '${_clients.length} registo(s) na base local',
              padding: EdgeInsets.zero,
              child: _loading
                  ? const TableSkeleton(columns: 6)
                  : _error != null
                  ? EmptyState(
                      icon: Icons.error_outline,
                      title: 'Erro ao carregar clientes',
                      message: _error!,
                      actionLabel: 'Tentar novamente',
                      actionIcon: Icons.refresh_rounded,
                      onAction: _load,
                    )
                  : _clients.isEmpty
                  ? EmptyState(
                      icon: Icons.groups_outlined,
                      title: 'Ainda não há clientes registados',
                      message: 'Adicione um cliente para registar encomendas, entregas e controlo de garrafões.',
                      actionLabel: 'Novo cliente',
                      onAction: _openCreateDialog,
                    )
                  : LayoutBuilder(
                      builder: (context, box) {
                        final body = theme.textTheme.bodyLarge?.copyWith(
                          color: tokens.textStrong,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        );
                        return SingleChildScrollView(
                          child: PagedTable(
                            total: _clients.length,
                            page: _page,
                            onPage: (p) => setState(() => _page = p),
                            table: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: ConstrainedBox(
                                // A tabela ocupa toda a largura do cartão.
                                constraints: BoxConstraints(
                                  minWidth: box.maxWidth,
                                ),
                                child: DataTable(
                                  showCheckboxColumn: _selecting,
                                  onSelectAll: (all) => setState(() {
                                    _selected = all == true
                                        ? {for (final c in _clients) c.id}
                                        : {};
                                  }),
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
                                    DataColumn(label: Text('CÓDIGO')),
                                    DataColumn(label: Text('TELEFONE')),
                                    DataColumn(label: Text('MORADA')),
                                    DataColumn(label: Text('ESTADO')),
                                    DataColumn(label: Text('ATUALIZADO')),
                                  ],
                                  rows: [
                                    for (final client in pageOf(
                                      _clients,
                                      _page,
                                    ))
                                      DataRow(
                                        selected:
                                            _selecting &&
                                            _selected.contains(client.id),
                                        onSelectChanged: (_) {
                                          if (!_selecting) {
                                            _openDetails(client);
                                            return;
                                          }
                                          setState(() {
                                            if (!_selected.remove(client.id)) {
                                              _selected.add(client.id);
                                            }
                                          });
                                        },
                                        cells: [
                                          DataCell(
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                CircleAvatar(
                                                  radius: 18,
                                                  backgroundColor: theme
                                                      .colorScheme
                                                      .primaryContainer,
                                                  foregroundColor: theme
                                                      .colorScheme
                                                      .onPrimaryContainer,
                                                  child: Text(
                                                    client.name.trim().isEmpty
                                                        ? '?'
                                                        : client.name
                                                              .trim()[0]
                                                              .toUpperCase(),
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(
                                                  width: JolajuSpacing.x3,
                                                ),
                                                Text(
                                                  client.name,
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
                                              ],
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              client.code,
                                              style: body?.copyWith(
                                                color: tokens.textMuted,
                                              ),
                                            ),
                                          ),
                                          DataCell(Text(client.phone)),
                                          DataCell(
                                            ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxWidth: 300,
                                              ),
                                              child: Text(
                                                client.addressLine,
                                                overflow: TextOverflow.ellipsis,
                                                style: body?.copyWith(
                                                  color: tokens.textMuted,
                                                ),
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            ClientStatusChip(
                                              status: client.status,
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              Formats.date(client.updatedAt),
                                              style: body?.copyWith(
                                                color: tokens.textMuted,
                                              ),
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

class ClientStatusChip extends StatelessWidget {
  const ClientStatusChip({super.key, required this.status});

  final ClientStatus status;

  @override
  Widget build(BuildContext context) {
    final (tone, icon) = switch (status) {
      ClientStatus.ativo => (SemanticTone.success, Icons.check_circle_outline),
      ClientStatus.inativo => (
        SemanticTone.neutral,
        Icons.pause_circle_outline,
      ),
    };
    return StatusChip(label: status.label, tone: tone, icon: icon);
  }
}

class _CreateClientDialog extends StatefulWidget {
  const _CreateClientDialog({this.editing});

  /// Cliente a alterar; `null` para um cliente novo.
  final Client? editing;

  @override
  State<_CreateClientDialog> createState() => _CreateClientDialogState();
}

class _CreateClientDialogState extends State<_CreateClientDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _quadraController = TextEditingController();
  final _buildingController = TextEditingController();
  final _apartmentController = TextEditingController();
  final _referenceController = TextEditingController();
  final _notesController = TextEditingController();

  ResidenceType _residenceType = ResidenceType.casa;
  bool _consentOperational = true;
  bool _consentMarketing = false;
  bool _saving = false;
  String? _error;
  PhoneCheckResult? _phoneCheck;

  /// Planos ativos; o novo cliente começa logo subscrito ao escolhido
  /// (`null` = sem plano, cliente independente).
  List<Map<String, dynamic>> _plans = const [];
  String? _planId;

  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final c = widget.editing;
    if (c != null) {
      _nameController.text = c.name;
      _phoneController.text = c.phoneRaw.isEmpty ? c.phone : c.phoneRaw;
      _quadraController.text = c.block;
      _buildingController.text = c.building ?? '';
      _apartmentController.text = c.apartment ?? '';
      _referenceController.text = c.locationReference;
      _notesController.text = c.notes ?? '';
      _residenceType = c.residenceType;
    } else {
      context.read<AppDependencies>().catalog.listPlans().then((plans) {
        if (!mounted) return;
        final active = [
          for (final p in plans)
            if (p['active'] != false) p,
        ];
        setState(() {
          _plans = active;
          _planId = active.isEmpty ? null : active.first['id']?.toString();
        });
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _quadraController.dispose();
    _buildingController.dispose();
    _apartmentController.dispose();
    _referenceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _verifyPhone(String raw) async {
    if (raw.trim().length < 9) {
      if (_phoneCheck != null) setState(() => _phoneCheck = null);
      return;
    }
    var check = await context.read<AppDependencies>().clients.checkPhone(raw);
    if (!mounted) return;
    // O próprio cliente não conta como duplicado.
    if (check.existing?.id == widget.editing?.id && check.existing != null) {
      check = PhoneCheckResult(normalizedPhone: check.normalizedPhone);
    }
    setState(() => _phoneCheck = check);
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final deps = context.read<AppDependencies>();
      final editing = widget.editing;
      if (editing != null) {
        final updated = await deps.clients.updateLocal(
          editing,
          name: _nameController.text,
          phoneRaw: _phoneController.text,
          block: _quadraController.text.trim(),
          residenceType: _residenceType,
          building: _buildingController.text,
          apartment: _residenceType.isBuilding ? _apartmentController.text : '',
          locationReference: _referenceController.text,
          notes: _notesController.text,
        );
        if (!mounted) return;
        Navigator.of(context).pop(updated);
        return;
      }
      final created = await deps.clients.createLocal(
        name: _nameController.text,
        phoneRaw: _phoneController.text,
        block: _quadraController.text.trim(),
        residenceType: _residenceType,
        building: _buildingController.text,
        apartment: _residenceType.isBuilding ? _apartmentController.text : '',
        locationReference: _referenceController.text,
        notes: _notesController.text,
        consentOperational: _consentOperational,
        consentMarketing: _consentMarketing,
        registeredBy: deps.auth.user?.id,
        customerType: _planId == null ? 'ANONIMO' : 'SUBSCRITO',
      );
      final planId = _planId;
      if (planId != null) {
        await deps.catalog.subscribe(
          clientId: created.id,
          planId: planId,
          startsOn: DateTime.now(),
        );
        // Pagamento do plano, como no registo feito pelo operador.
        final plan = _plans.firstWhere(
          (p) => p['id']?.toString() == planId,
          orElse: () => const {},
        );
        final price = (plan['price'] as num?)?.toDouble() ?? 0;
        if (price > 0) {
          await deps.finance.addMovement(
            type: MovementType.entrada,
            amount: price,
            category: 'Subscrição',
            description: 'Subscrição · ${created.name}',
            paymentMethod: PaymentMethod.dinheiro,
            responsible: deps.auth.user?.fullName ?? 'Gestão',
            clientId: created.id,
          );
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on AppException catch (exception) {
      setState(() {
        _error = exception.message;
        _saving = false;
      });
    } on FormatException catch (exception) {
      setState(() {
        _error = exception.message;
        _saving = false;
      });
    } catch (error) {
      setState(() {
        _error = 'Não foi possível guardar o cliente: $error';
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    final isBuilding = _residenceType.isBuilding;
    String? required(String? v, String message) =>
        (v == null || v.trim().isEmpty) ? message : null;

    return AlertDialog(
      title: Text(_isEdit ? 'Editar cliente' : 'Novo cliente'),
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
                  const SizedBox(height: JolajuSpacing.x4),
                ],
                TextFormField(
                  controller: _nameController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Nome completo *',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().length < 2) {
                      return 'Indique o nome completo do cliente.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: JolajuSpacing.x3),
                TextFormField(
                  controller: _phoneController,
                  onChanged: _verifyPhone,
                  decoration: InputDecoration(
                    labelText: 'Telemóvel (+244) *',
                    hintText: '923 456 789',
                    helperText: _phoneCheck == null
                        ? null
                        : _phoneCheck!.exists
                        ? 'Telefone já associado a ${_phoneCheck!.existing!.name}'
                        : _phoneCheck!.isValid
                        ? 'Normalizado: ${_phoneCheck!.normalizedPhone}'
                        : _phoneCheck!.error,
                    helperStyle: TextStyle(
                      color:
                          _phoneCheck?.exists == true ||
                              _phoneCheck?.isValid == false
                          ? tokens.danger
                          : tokens.success,
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Indique o número de telemóvel.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: JolajuSpacing.x3),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<ResidenceType>(
                        initialValue: _residenceType,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Tipo de morada',
                        ),
                        items: [
                          for (final type in ResidenceType.choices)
                            DropdownMenuItem(
                              value: type,
                              child: Text(type.label),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(() => _residenceType = value);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: JolajuSpacing.x3),
                Text(
                  Caala.name,
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: tokens.textMuted),
                ),
                const SizedBox(height: JolajuSpacing.x2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _quadraController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Quadra nº *',
                        ),
                        validator: (value) => Caala.isValidQuadra(value ?? '')
                            ? null
                            : 'Indique o número da quadra.',
                      ),
                    ),
                    const SizedBox(width: JolajuSpacing.x3),
                    Expanded(
                      child: TextFormField(
                        controller: _buildingController,
                        decoration: InputDecoration(
                          labelText: isBuilding ? 'Prédio *' : 'Casa nº *',
                        ),
                        validator: (v) => required(
                          v,
                          isBuilding
                              ? 'Indique o número do prédio.'
                              : 'Indique o número da casa.',
                        ),
                      ),
                    ),
                    if (isBuilding) ...[
                      const SizedBox(width: JolajuSpacing.x3),
                      Expanded(
                        child: TextFormField(
                          controller: _apartmentController,
                          decoration: const InputDecoration(
                            labelText: 'Apartamento *',
                          ),
                          validator: (v) =>
                              required(v, 'Indique o apartamento.'),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: JolajuSpacing.x3),
                if (!_isEdit) ...[
                  DropdownButtonFormField<String?>(
                    initialValue: _planId,
                    key: ValueKey('plan-${_plans.length}'),
                    decoration: const InputDecoration(labelText: 'Plano *'),
                    items: [
                      for (final p in _plans)
                        DropdownMenuItem<String?>(
                          value: p['id']?.toString(),
                          child: Text(
                            '${p['name']} · ${Formats.money((p['price'] as num?) ?? 0)}',
                          ),
                        ),
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Sem plano (independente)'),
                      ),
                    ],
                    onChanged: (v) => setState(() => _planId = v),
                  ),
                  const SizedBox(height: JolajuSpacing.x3),
                ],
                TextFormField(
                  controller: _notesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Observações (opcional)',
                  ),
                ),
                if (!_isEdit) ...[
                  const SizedBox(height: JolajuSpacing.x3),
                  CheckboxListTile(
                    value: _consentOperational,
                    onChanged: (value) {
                      setState(() => _consentOperational = value ?? false);
                    },
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Consentimento operacional (obrigatório)',
                    ),
                    subtitle: const Text(
                      'Autoriza contacto para entregas e gestão de garrafões.',
                    ),
                  ),
                  CheckboxListTile(
                    value: _consentMarketing,
                    onChanged: (value) {
                      setState(() => _consentMarketing = value ?? false);
                    },
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Consentimento para campanhas'),
                    subtitle: const Text(
                      'Autoriza comunicações promocionais por SMS.',
                    ),
                  ),
                ],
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
          child: Text(
            _saving
                ? 'A guardar...'
                : _isEdit
                ? 'Guardar alterações'
                : 'Guardar cliente',
          ),
        ),
      ],
    );
  }
}
