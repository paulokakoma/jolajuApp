import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/client.dart';
import '../../data/repositories/client_repository.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_card.dart';
import '../widgets/status_chip.dart';

/// Diálogo de novo cliente. Devolve o cliente criado, ou `null`.
Future<Client?> showCreateClientDialog(BuildContext context) {
  return showDialog<Client>(
    context: context,
    builder: (_) => const _CreateClientDialog(),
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
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${created.name} guardado neste dispositivo. Será sincronizado quando houver ligação.',
        ),
      ),
    );
  }

  Future<void> _openDetailDialog(Client client) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ClientDetailDialog(
        client: client,
        onUpdated: () {
          widget.onDataChanged();
          context.read<AppDependencies>().sync.refreshCounts();
          _load();
        },
      ),
    );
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
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? EmptyState(
                          icon: Icons.error_outline,
                          title: 'Erro ao carregar clientes',
                          message: _error!,
                          actionLabel: 'Tentar novamente',
                          onAction: _load,
                        )
                      : _clients.isEmpty
                          ? EmptyState(
                              icon: Icons.groups_outlined,
                              title: 'Ainda não há clientes registados',
                              message:
                                  'Adicione um cliente para registar encomendas, entregas e controlo de garrafões.',
                              actionLabel: 'Novo cliente',
                              onAction: _openCreateDialog,
                            )
                          : SingleChildScrollView(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: DataTable(
                                  showCheckboxColumn: false,
                                  columns: const [
                                    DataColumn(label: Text('CÓDIGO')),
                                    DataColumn(label: Text('NOME')),
                                    DataColumn(label: Text('TELEFONE')),
                                    DataColumn(label: Text('MORADA')),
                                    DataColumn(label: Text('ESTADO')),
                                    DataColumn(label: Text('ORIGEM')),
                                    DataColumn(label: Text('SINCRONIZAÇÃO')),
                                    DataColumn(label: Text('ATUALIZADO')),
                                  ],
                                  rows: [
                                    for (final client in _clients)
                                      DataRow(
                                        onSelectChanged: (_) =>
                                            _openDetailDialog(client),
                                        cells: [
                                          DataCell(
                                            Text(
                                              client.code,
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
                                            Text(
                                              client.name,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                color: tokens.textStrong,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              client.phone,
                                              style: const TextStyle(
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxWidth: 260,
                                              ),
                                              child: Text(
                                                client.addressLine,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ),
                                          DataCell(
                                            _ClientStatusChip(
                                              status: client.status,
                                            ),
                                          ),
                                          DataCell(Text(client.source.label)),
                                          DataCell(
                                            SyncStatusChip(
                                              syncStatus: client.syncStatus,
                                            ),
                                          ),
                                          DataCell(
                                            Text(
                                              Formats.date(client.updatedAt),
                                              style: const TextStyle(
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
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
          ),
        ],
      ),
    );
  }
}

class _ClientStatusChip extends StatelessWidget {
  const _ClientStatusChip({required this.status});

  final ClientStatus status;

  @override
  Widget build(BuildContext context) {
    final (tone, icon) = switch (status) {
      ClientStatus.ativo => (SemanticTone.success, Icons.check_circle_outline),
      ClientStatus.interessado => (SemanticTone.info, Icons.thumb_up_outlined),
      ClientStatus.prospecto => (SemanticTone.neutral, Icons.person_outline),
      ClientStatus.inativo => (SemanticTone.neutral, Icons.pause_circle_outline),
    };
    return StatusChip(label: status.label, tone: tone, icon: icon);
  }
}

class _CreateClientDialog extends StatefulWidget {
  const _CreateClientDialog();

  @override
  State<_CreateClientDialog> createState() => _CreateClientDialogState();
}

class _CreateClientDialogState extends State<_CreateClientDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _blockController = TextEditingController();
  final _buildingController = TextEditingController();
  final _apartmentController = TextEditingController();
  final _referenceController = TextEditingController();
  final _notesController = TextEditingController();

  ResidenceType _residenceType = ResidenceType.casa;
  ClientStatus _status = ClientStatus.ativo;
  bool _consentOperational = true;
  bool _consentMarketing = false;
  bool _saving = false;
  String? _error;
  PhoneCheckResult? _phoneCheck;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _blockController.dispose();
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
    final check = await context.read<AppDependencies>().clients.checkPhone(raw);
    if (!mounted) return;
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
      final created = await deps.clients.createLocal(
        name: _nameController.text,
        phoneRaw: _phoneController.text,
        block: _blockController.text,
        residenceType: _residenceType,
        building: _buildingController.text,
        apartment: _apartmentController.text,
        locationReference: _referenceController.text,
        notes: _notesController.text,
        status: _status,
        consentOperational: _consentOperational,
        consentMarketing: _consentMarketing,
        registeredBy: deps.auth.user?.id,
      );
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
    final showBuilding = _residenceType == ResidenceType.apartamento ||
        _residenceType == ResidenceType.predio;
    final showApartment = _residenceType == ResidenceType.apartamento;

    return AlertDialog(
      title: const Text('Novo cliente'),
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
                      color: _phoneCheck?.exists == true ||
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
                        decoration: const InputDecoration(
                          labelText: 'Tipo de residência',
                        ),
                        items: [
                          for (final type in ResidenceType.values)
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
                    const SizedBox(width: JolajuSpacing.x3),
                    Expanded(
                      child: DropdownButtonFormField<ClientStatus>(
                        initialValue: _status,
                        decoration: const InputDecoration(
                          labelText: 'Estado inicial',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: ClientStatus.prospecto,
                            child: Text('Prospecto'),
                          ),
                          DropdownMenuItem(
                            value: ClientStatus.interessado,
                            child: Text('Interessado'),
                          ),
                          DropdownMenuItem(
                            value: ClientStatus.ativo,
                            child: Text('Ativo'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) setState(() => _status = value);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: JolajuSpacing.x3),
                TextFormField(
                  controller: _blockController,
                  decoration: const InputDecoration(
                    labelText: 'Zona / Bloco *',
                    hintText: 'Ex.: Kilamba Bloco B',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Indique o bloco ou zona.';
                    }
                    return null;
                  },
                ),
                if (showBuilding || showApartment) ...[
                  const SizedBox(height: JolajuSpacing.x3),
                  Row(
                    children: [
                      if (showBuilding)
                        Expanded(
                          child: TextFormField(
                            controller: _buildingController,
                            decoration: const InputDecoration(
                              labelText: 'Edifício *',
                            ),
                          ),
                        ),
                      if (showBuilding && showApartment)
                        const SizedBox(width: JolajuSpacing.x3),
                      if (showApartment)
                        Expanded(
                          child: TextFormField(
                            controller: _apartmentController,
                            decoration: const InputDecoration(
                              labelText: 'Apartamento *',
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: JolajuSpacing.x3),
                TextFormField(
                  controller: _referenceController,
                  decoration: const InputDecoration(
                    labelText: 'Referência de localização *',
                    hintText: 'Ex.: Portão azul ao lado da farmácia',
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Indique uma referência de localização.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: JolajuSpacing.x3),
                TextFormField(
                  controller: _notesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Observações',
                  ),
                ),
                const SizedBox(height: JolajuSpacing.x3),
                CheckboxListTile(
                  value: _consentOperational,
                  onChanged: (value) {
                    setState(() => _consentOperational = value ?? false);
                  },
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Consentimento operacional (obrigatório)'),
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
                    'Autoriza comunicações promocionais por WhatsApp.',
                  ),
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
          child: Text(_saving ? 'A guardar...' : 'Guardar cliente'),
        ),
      ],
    );
  }
}

class _ClientDetailDialog extends StatefulWidget {
  const _ClientDetailDialog({
    required this.client,
    required this.onUpdated,
  });

  final Client client;
  final VoidCallback onUpdated;

  @override
  State<_ClientDetailDialog> createState() => _ClientDetailDialogState();
}

class _ClientDetailDialogState extends State<_ClientDetailDialog> {
  late Client _client;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _client = widget.client;
  }

  Future<void> _changeStatus(ClientStatus next) async {
    String? reason;
    if (next == ClientStatus.inativo) {
      reason = await _askReason();
      if (reason == null) return;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final deps = context.read<AppDependencies>();
      final updated = await deps.clients.changeStatus(
        _client,
        next,
        reason: reason,
      );
      if (!mounted) return;
      setState(() {
        _client = updated;
        _busy = false;
      });
      widget.onUpdated();
    } on AppException catch (exception) {
      setState(() {
        _error = exception.message;
        _busy = false;
      });
    }
  }

  Future<String?> _askReason() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        // Em janelas baixas o formulário faz scroll em vez de transbordar.
        scrollable: true,
        title: const Text('Inativar cliente'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Motivo da inativação *',
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Inativar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || result.isEmpty) return null;
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);

    return AlertDialog(
      // Em janelas baixas o formulário faz scroll em vez de transbordar.
      scrollable: true,
      title: Row(
        children: [
          Expanded(child: Text(_client.name)),
          _ClientStatusChip(status: _client.status),
        ],
      ),
      content: SizedBox(
        width: JolajuSizes.dialogMd,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              Text(_error!, style: TextStyle(color: tokens.danger)),
              const SizedBox(height: JolajuSpacing.x3),
            ],
            _InfoLine('Código', _client.code),
            _InfoLine('Telemóvel', _client.phone),
            _InfoLine('Morada', _client.addressLine),
            _InfoLine('Referência', _client.locationReference),
            _InfoLine('Origem', _client.source.label),
            _InfoLine('Criado em', Formats.dateTime(_client.createdAt)),
            if (_client.notes != null && _client.notes!.isNotEmpty)
              _InfoLine('Observações', _client.notes!),
            const SizedBox(height: JolajuSpacing.x4),
            Text(
              'Alterar estado',
              style: theme.textTheme.labelMedium?.copyWith(
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(height: JolajuSpacing.x2),
            Wrap(
              spacing: JolajuSpacing.x2,
              runSpacing: JolajuSpacing.x2,
              children: [
                for (final next in ClientStatus.values)
                  if (next != _client.status)
                    OutlinedButton(
                      onPressed: _busy ? null : () => _changeStatus(next),
                      child: Text(next.label),
                    ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fechar'),
        ),
      ],
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: JolajuSpacing.x2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: tokens.textStrong,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
