import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/client.dart';
import '../../data/repositories/details_repository.dart';
import '../../data/repositories/sms_repository.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/jolaju_snackbar.dart';
import '../widgets/section_card.dart';
import 'orders_screen.dart' show showCreateOrderDialog;
import 'clients_screen.dart' show ClientStatusChip, showEditClientDialog;
import 'detail_parts.dart';

/// Página de detalhes de um cliente: contacto, números, encomendas, entregas
/// e movimentos, e a mudança de estado.
class ClientDetailsScreen extends StatefulWidget {
  const ClientDetailsScreen({
    super.key,
    required this.clientId,
    required this.onBack,
    required this.onDataChanged,
  });

  final String clientId;
  final VoidCallback onBack;
  final VoidCallback onDataChanged;

  @override
  State<ClientDetailsScreen> createState() => _ClientDetailsScreenState();
}

class _ClientDetailsScreenState extends State<ClientDetailsScreen> {
  ClientDetails? _details;
  bool _busy = false;

  /// Plano da subscrição ativa (só informação).
  String? _plan;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final deps = context.read<AppDependencies>();
    final details = await deps.details.client(widget.clientId);
    String? plan;
    try {
      final subs = await deps.catalog.subscriptionsOf(widget.clientId);
      for (final sub in subs) {
        if (sub['status'] == 'ATIVA') plan = sub['planName']?.toString();
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _details = details;
      _plan = plan;
    });
  }

  Future<void> _schedule(Client client) async {
    final created = await showCreateOrderDialog(context, client: client);
    if (created == null || !mounted) return;
    showJolajuSnack(context, 'Entrega ${created.code} agendada.');
    widget.onDataChanged();
    await _load();
  }

  Future<void> _changeStatus(ClientStatus next) async {
    final client = _details?.client;
    if (client == null) return;
    String? reason;
    if (next == ClientStatus.inativo) {
      reason = await showReasonDialog(
        context,
        title: 'Inativar ${client.name}?',
        message:
            'O cliente deixa de aparecer nas encomendas novas. O histórico '
            'mantém-se.',
        confirmLabel: 'Inativar cliente',
        reasonLabel: 'Motivo da inativação',
      );
      if (reason == null) return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final deps = context.read<AppDependencies>();
      await deps.clients.changeStatus(client, next, reason: reason);
      widget.onDataChanged();
      await deps.sync.refreshCounts();
      await _load();
      if (!mounted) return;
      showJolajuSnack(context, '${client.name} passou a ${next.label}.');
    } on AppException catch (e) {
      if (!mounted) return;
      showJolajuSnack(context, e.message, icon: Icons.error_outline_rounded);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit() async {
    final client = _details?.client;
    if (client == null) return;
    final updated = await showEditClientDialog(context, client);
    if (updated == null || !mounted) return;
    widget.onDataChanged();
    await context.read<AppDependencies>().sync.refreshCounts();
    await _load();
    if (!mounted) return;
    showJolajuSnack(context, 'Dados de ${updated.name} guardados.');
  }

  Future<void> _delete() async {
    final client = _details?.client;
    if (client == null) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Apagar ${client.name}?',
      message:
          'O cliente sai da lista de clientes. As encomendas, entregas e '
          'pagamentos dele ficam no histórico e nos relatórios.',
      confirmLabel: 'Apagar cliente',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final deps = context.read<AppDependencies>();
      await deps.clients.deleteLocal(client);
      widget.onDataChanged();
      await deps.sync.refreshCounts();
      if (!mounted) return;
      showJolajuSnack(context, '${client.name} foi apagado.');
      widget.onBack();
    } on AppException catch (e) {
      if (!mounted) return;
      showJolajuSnack(context, e.message, icon: Icons.error_outline_rounded);
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _details;
    if (d == null) return const DetailSkeleton();
    final c = d.client;
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(JolajuSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailHeader(
            backLabel: 'Clientes',
            onBack: widget.onBack,
            title: c.name,
            subtitle: [
              c.code,
              c.phone,
              c.addressLine,
              if (c.notes?.trim().isNotEmpty ?? false) c.notes!.trim(),
            ].join(' · '),
            status: ClientStatusChip(status: c.status),
            actions: [
              FilledButton.icon(
                onPressed: _busy ? null : () => _schedule(c),
                icon: const Icon(Icons.event_available_rounded, size: 18),
                label: const Text('Agendar entrega'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _edit,
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Editar'),
              ),
              OutlinedButton.icon(
                onPressed: () => sendSmsToClient(context, c),
                icon: const Icon(Icons.sms_outlined, size: 18),
                label: const Text('Enviar SMS'),
              ),
              PopupMenuButton<ClientStatus>(
                enabled: !_busy,
                tooltip: 'Alterar estado',
                position: PopupMenuPosition.under,
                onSelected: _changeStatus,
                itemBuilder: (_) => [
                  for (final s in ClientStatus.values)
                    if (s != c.status)
                      PopupMenuItem(value: s, child: Text(s.label)),
                ],
                child: IgnorePointer(
                  child: OutlinedButton.icon(
                    onPressed: () {},
                    icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                    label: const Text('Alterar estado'),
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _delete,
                style: OutlinedButton.styleFrom(
                  foregroundColor: JolajuColors.danger,
                ),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('Apagar'),
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x6),
          DetailStats(
            children: [
              DetailStat(
                label: 'Plano',
                value: _plan ?? 'Sem plano',
                detail: _plan == null
                    ? 'Cliente independente'
                    : 'Subscrição ativa',
              ),
              DetailStat(
                label: 'Total pago',
                value: Formats.money(d.spent, withSymbol: false),
                unit: 'AOA',
                detail: 'Pagamentos registados',
              ),
              DetailStat(
                label: 'Garrafões entregues',
                value: Formats.integer(d.bottlesDelivered),
                detail: '${d.bottlesHeld} em posse do cliente',
              ),
              DetailStat(
                label: 'Última entrega',
                value: d.lastDelivery == null
                    ? '—'
                    : Formats.date(d.lastDelivery),
                detail: d.lastDelivery == null
                    ? 'Ainda sem entregas'
                    : Formats.relative(d.lastDelivery),
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x5),
          SectionCard(
            title: 'Últimas entregas',
            padding: const EdgeInsets.symmetric(horizontal: JolajuSpacing.x5),
            child: DetailList(
              empty: 'Ainda não há entregas.',
              children: [
                for (final e in d.deliveries.take(5))
                  DeliveryLine(
                    delivery: e,
                    primary: e.courierName.isEmpty ? '—' : e.courierName,
                  ),
              ],
            ),
          ),
          if (_busy) ...[
            const SizedBox(height: JolajuSpacing.x3),
            LinearProgressIndicator(color: theme.colorScheme.primary),
          ],
        ],
      ),
    );
  }
}

/// SMS a um cliente: fica na fila e segue ao sincronizar (só leitura para o
/// cliente, que não responde).
Future<void> sendSmsToClient(BuildContext context, Client c) async {
  final controller = TextEditingController();
  final text = await showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text('SMS para ${c.name}'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: controller,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            maxLength: 640,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Mensagem',
              alignLabelWithHint: true,
              helperText: c.phone,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            onPressed: controller.text.trim().isEmpty
                ? null
                : () => Navigator.pop(context, controller.text.trim()),
            icon: const Icon(Icons.send_rounded, size: 18),
            label: const Text('Enviar'),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  if (text == null || !context.mounted) return;
  final deps = context.read<AppDependencies>();
  await deps.sms.queue([
    SmsRecipient(phone: c.phone, clientId: c.id, clientName: c.name),
  ], text);
  await deps.sync.refreshCounts();
  if (context.mounted) {
    showJolajuSnack(
      context,
      'SMS na fila. Segue ao sincronizar.',
      icon: Icons.sms_outlined,
    );
  }
}
