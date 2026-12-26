import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/api/api_error.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../data/models/client.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/jolaju_snackbar.dart';
import '../widgets/section_card.dart';
import 'orders_screen.dart';

/// Garrafão em nome do cliente; pode ser retirado por rescisão do contrato.
/// Daqui também se agenda uma entrega para o cliente.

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
    // Offline-first: lê sempre a cópia local.
    const online = true;
    List<Map<String, dynamic>> bottles = const [];
    if (online) {
      try {
        bottles = await deps.catalog.bottlesOf(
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

  /// Nova encomenda (e entrega) para este cliente.
  Future<void> _schedule() async {
    final created = await showCreateOrderDialog(context, client: widget.client);
    if (created == null || !mounted) return;
    showJolajuSnack(context, 'Entrega ${created.code} agendada.');
    widget.onChanged();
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
        await deps.catalog.adjustBottles(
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
        unawaited(deps.sync.refreshCounts());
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
      trailing: bottles == null || !_online || bottles.isEmpty
          ? FilledButton.icon(
              onPressed: _busy ? null : _schedule,
              icon: const Icon(Icons.event_available_rounded, size: 18),
              label: const Text('Agendar entrega'),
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
