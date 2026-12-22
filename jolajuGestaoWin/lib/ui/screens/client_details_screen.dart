import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/errors/app_exception.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/client.dart';
import '../../data/models/finance.dart';
import '../../data/models/order.dart';
import '../../data/repositories/details_repository.dart';
import '../../data/repositories/sms_repository.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/jolaju_snackbar.dart';
import '../widgets/section_card.dart';
import 'client_bottle.dart';
import 'client_subscription.dart';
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final details = await context.read<AppDependencies>().details.client(
      widget.clientId,
    );
    if (!mounted) return;
    setState(() => _details = details);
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
            subtitle: '${c.code} · ${c.phone} · ${c.addressLine}',
            status: ClientStatusChip(status: c.status),
            actions: [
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
                label: 'Encomendas',
                value: '${d.ordersTotal}',
                detail: d.ordersOpen == 0
                    ? 'Nenhuma em aberto'
                    : '${d.ordersOpen} em aberto',
              ),
              DetailStat(
                label: 'Total pago',
                value: Formats.compactMoney(d.spent),
                detail: 'Em entregas concluídas',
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
          LayoutBuilder(
            builder: (context, box) {
              final orders = SectionCard(
                title: 'Encomendas',
                subtitle: 'As 10 mais recentes',
                padding: const EdgeInsets.symmetric(
                  horizontal: JolajuSpacing.x5,
                ),
                child: DetailList(
                  empty: 'Ainda não há encomendas.',
                  children: [for (final o in d.orders) _OrderLine(order: o)],
                ),
              );
              final deliveries = SectionCard(
                title: 'Entregas',
                subtitle: 'As 10 mais recentes',
                padding: const EdgeInsets.symmetric(
                  horizontal: JolajuSpacing.x5,
                ),
                child: DetailList(
                  empty: 'Ainda não há entregas.',
                  children: [
                    for (final e in d.deliveries)
                      DeliveryLine(
                        delivery: e,
                        primary: e.courierName.isEmpty
                            ? 'Sem entregador'
                            : e.courierName,
                      ),
                  ],
                ),
              );
              if (box.maxWidth < 1040) {
                return Column(
                  children: [
                    orders,
                    const SizedBox(height: JolajuSpacing.x5),
                    deliveries,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: orders),
                  const SizedBox(width: JolajuSpacing.x5),
                  Expanded(child: deliveries),
                ],
              );
            },
          ),
          const SizedBox(height: JolajuSpacing.x5),
          SectionCard(
            title: 'Movimentos financeiros',
            subtitle: 'Os 10 mais recentes deste cliente',
            padding: const EdgeInsets.symmetric(horizontal: JolajuSpacing.x5),
            child: DetailList(
              empty: 'Ainda não há movimentos.',
              children: [
                for (final m in d.movements) _MovementLine(movement: m),
              ],
            ),
          ),
          const SizedBox(height: JolajuSpacing.x5),
          ClientSubscriptionCard(
            client: c,
            onChanged: () {
              widget.onDataChanged();
              _load();
            },
          ),
          const SizedBox(height: JolajuSpacing.x5),
          ClientBottleCard(
            client: c,
            onChanged: () {
              widget.onDataChanged();
              _load();
            },
          ),
          const SizedBox(height: JolajuSpacing.x5),
          SectionCard(
            title: 'Dados do cliente',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Info('Referência', c.locationReference),
                _Info('Origem', c.source.label),
                _Info('Registado em', Formats.dateTime(c.createdAt)),
                if (c.notes != null && c.notes!.isNotEmpty)
                  _Info('Observações', c.notes!),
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

class _OrderLine extends StatelessWidget {
  const _OrderLine({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x3),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(
              Formats.date(order.createdAt),
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.textMuted,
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
                  order.code,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: tokens.textStrong,
                  ),
                ),
                Text(
                  '${order.bottlesFull} garrafão(ões) · ${order.status.label}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Text(
            Formats.money(order.totalAmount),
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

class _MovementLine extends StatelessWidget {
  const _MovementLine({required this.movement});

  final FinanceMovement movement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final isIn = movement.type == MovementType.entrada;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x3),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(
              Formats.date(movement.occurredAt),
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.textMuted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: JolajuSpacing.x3),
          Expanded(
            child: Text(
              '${movement.description} · ${movement.category}',
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: tokens.textBody,
              ),
            ),
          ),
          Text(
            '${isIn ? '+' : '−'}${Formats.money(movement.amount)}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: isIn ? tokens.success : tokens.danger,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.label, this.value);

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
            width: 140,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.textMuted,
              ),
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
