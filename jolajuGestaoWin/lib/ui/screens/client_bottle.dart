import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/api/api_error.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../data/models/client.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/jolaju_snackbar.dart';
import '../widgets/section_card.dart';
import '../widgets/sync_actions.dart';

/// Garrafão em nome do cliente. O primeiro é atribuído pela gestão logo que
/// o cliente é registado (com aprovação); pode ser retirado por rescisão do
/// contrato. Tudo isto é feito no servidor: precisa de ligação.

/// Propõe a atribuição do primeiro garrafão a [client]. Devolve `true` se o
/// gestor aprovou e a atribuição foi feita.
Future<bool> proposeFirstBottle(BuildContext context, Client client) async {
  final deps = context.read<AppDependencies>();
  if (!await ensureOnline(context)) return false;
  // O cliente acabado de registar tem de chegar primeiro ao servidor.
  await deps.sync.syncNow();
  try {
    if (!await deps.api.clientExists(client.id)) return false;
    final held = await deps.api.bottlesOf(
      holderType: 'CLIENTE',
      holderId: client.id,
    );
    if (held.isNotEmpty) return false;
    final stock = await deps.api.bottlesOf(holderType: 'ARMAZEM', size: 100);
    final next = stock.firstWhere(
      (b) => b['physicalState'] == 'CHEIO',
      orElse: () => const {},
    );
    if (next.isEmpty || !context.mounted) return false;

    final approved = await showConfirmDialog(
      context,
      title: 'Atribuir o primeiro garrafão?',
      message:
          'O garrafão ${next['code']} fica em nome de ${client.name} e o '
          'cliente passa a Ativo. A atribuição fica registada no histórico do '
          'garrafão.',
      confirmLabel: 'Aprovar atribuição',
      cancelLabel: 'Mais tarde',
    );
    if (!approved || !context.mounted) return false;

    await deps.api.adjustBottles(
      bottleIds: [next['id'].toString()],
      toState: 'CHEIO',
      toHolderType: 'CLIENTE',
      toHolderId: client.id,
      reason: 'Primeiro garrafão (aprovado pela gestão)',
    );
    if (client.status != ClientStatus.ativo) {
      await deps.clients.changeStatus(client, ClientStatus.ativo);
      await deps.sync.syncNow();
    }
    if (context.mounted) {
      showJolajuSnack(context, '${next['code']} atribuído a ${client.name}.');
    }
    return true;
  } on ApiException catch (e) {
    if (context.mounted) {
      showJolajuSnack(context, e.message, icon: Icons.error_outline_rounded);
    }
    return false;
  }
}

/// Cartão da página do cliente com os garrafões em seu nome.
class ClientBottleCard extends StatefulWidget {
  const ClientBottleCard({
    super.key,
    required this.client,
    required this.onChanged,
  });

  final Client client;
  final VoidCallback onChanged;

  @override
  State<ClientBottleCard> createState() => _ClientBottleCardState();
}

class _ClientBottleCardState extends State<ClientBottleCard> {
  List<Map<String, dynamic>>? _bottles;
  bool _online = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final deps = context.read<AppDependencies>();
    final online = await ensureOnline(context);
    List<Map<String, dynamic>> bottles = const [];
    if (online) {
      try {
        bottles = await deps.api.bottlesOf(
          holderType: 'CLIENTE',
          holderId: widget.client.id,
        );
      } on ApiException {
        // Servidor indisponível: o cartão fica sem ações.
      }
    }
    if (!mounted) return;
    setState(() {
      _bottles = bottles;
      _online = online;
    });
  }

  Future<void> _assign() async {
    setState(() => _busy = true);
    final done = await proposeFirstBottle(context, widget.client);
    if (!mounted) return;
    setState(() => _busy = false);
    if (done) {
      widget.onChanged();
      await _load();
    }
  }

  Future<void> _rescind() async {
    final bottles = _bottles ?? const [];
    final codes = bottles.map((b) => b['code']).join(', ');
    final reason = await showReasonDialog(
      context,
      title: 'Retirar o garrafão de ${widget.client.name}?',
      message:
          'Rescisão do contrato: $codes volta ao armazém e o cliente passa a '
          'Inativo. O motivo fica no histórico do garrafão e do cliente.',
      confirmLabel: 'Retirar garrafão',
      reasonLabel: 'Motivo da rescisão',
    );
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    final deps = context.read<AppDependencies>();
    try {
      for (final b in bottles) {
        await deps.api.adjustBottles(
          bottleIds: [b['id'].toString()],
          toState: b['physicalState']?.toString() ?? 'VAZIO',
          toHolderType: 'ARMAZEM',
          reason: 'Rescisão do contrato: $reason',
        );
      }
      if (widget.client.status != ClientStatus.inativo) {
        await deps.clients.changeStatus(
          widget.client,
          ClientStatus.inativo,
          reason: 'Rescisão do contrato: $reason',
        );
        await deps.sync.syncNow();
      }
      if (!mounted) return;
      showJolajuSnack(context, 'Garrafão retirado de ${widget.client.name}.');
      widget.onChanged();
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      showJolajuSnack(context, e.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final bottles = _bottles;
    final muted = theme.textTheme.bodyMedium?.copyWith(color: tokens.textMuted);

    Widget body;
    if (bottles == null) {
      body = const LinearProgressIndicator();
    } else if (!_online) {
      body = Text(
        'Os garrafões são geridos no servidor; ficam disponíveis quando '
        'houver ligação.',
        style: muted,
      );
    } else if (bottles.isEmpty) {
      body = Text(
        'Este cliente ainda não tem garrafão em seu nome.',
        style: muted,
      );
    } else {
      body = Wrap(
        spacing: JolajuSpacing.x2,
        runSpacing: JolajuSpacing.x2,
        children: [
          for (final b in bottles)
            Chip(
              avatar: const Icon(Icons.water_drop_outlined, size: 16),
              label: Text(
                '${b['code']} · ${b['physicalState'] == 'CHEIO' ? 'cheio' : 'vazio'}',
                style: JolajuTypography.code(theme.textTheme.bodyMedium),
              ),
            ),
        ],
      );
    }

    return SectionCard(
      title: 'Garrafão do cliente',
      subtitle: 'Em nome do cliente; sem garrafão não há entregas',
      trailing: !_online || bottles == null
          ? null
          : bottles.isEmpty
          ? FilledButton.icon(
              onPressed: _busy ? null : _assign,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Atribuir primeiro garrafão'),
            )
          : OutlinedButton.icon(
              onPressed: _busy ? null : _rescind,
              icon: const Icon(Icons.assignment_return_outlined, size: 18),
              label: const Text('Retirar garrafão (rescisão)'),
            ),
      child: body,
    );
  }
}
