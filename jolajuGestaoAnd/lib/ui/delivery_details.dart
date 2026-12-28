import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/app_services.dart';
import '../core/utils/formatters.dart';
import '../data/remote/gestao_api.dart';
import 'forms.dart';
import 'labels.dart';
import 'widgets/common.dart';
import 'widgets/details_page.dart';

/// Pergunta e marca a entrega como feita. Devolve `true` se ficou feita.
Future<bool> markDelivered(BuildContext context, Json d) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Fazer a entrega?'),
      content: Text('${d.str('code')} · ${d.str('clientName', 'Cliente')}'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Voltar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Fazer entrega'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  return runAndNotify(
    context,
    () => context.read<AppServices>().api.completeDelivery(d),
    '${d.str('code')} marcada como entregue.',
  );
}

/// Detalhes de uma entrega, com todas as ações. As que não se aplicam
/// ficam inativas. [canDeliver] é `false` quando há outra do mesmo cliente
/// antes desta.
Future<void> openDeliveryDetails(
  BuildContext context,
  Json d, {
  bool canDeliver = true,
}) {
  final open = GestaoApi.isOpen(d);
  final courier = d.str('courierName');
  return openDetails(
    context,
    title: d.str('clientName', 'Cliente'),
    subtitle: [
      d.str('code'),
      if (d.str('clientPhone').isNotEmpty) d.str('clientPhone'),
    ].join(' · '),
    status: Labels.deliveryState(d),
    actions: [
      DetailAction(
        'Fazer entrega',
        Icons.local_shipping_outlined,
        primary: true,
        onPressed: open && canDeliver ? () => markDelivered(context, d) : null,
      ),
      DetailAction(
        'Remarcar',
        Icons.event_repeat,
        onPressed: open
            ? () async {
                await rescheduleDelivery(context, d);
                return true;
              }
            : null,
      ),
      DetailAction(
        'Cancelar entrega',
        Icons.cancel_outlined,
        onPressed: open
            ? () async {
                await cancelDelivery(context, d);
                return true;
              }
            : null,
      ),
      DetailAction(
        'Editar encomenda',
        Icons.edit_outlined,
        onPressed: d.str('orderId').isEmpty
            ? null
            : () async {
                await editOrder(context, d.str('orderId'));
                return true;
              },
      ),
      DetailAction(
        'Apagar',
        Icons.delete_outline,
        destructive: true,
        onPressed: d.str('orderId').isEmpty
            ? null
            : () => deleteOrder(
                context,
                orderId: d.str('orderId'),
                code: d.str('code'),
              ),
      ),
    ],
    fields: [
      ('Dia', Labels.when(d)),
      ('Entregador', courier.isEmpty ? 'Sem entregador' : courier),
      if (d.date('completedAt') != null)
        ('Feita em', Formatters.dateTime(d.date('completedAt'))),
      if (d.str('failureReason').isNotEmpty) ('Motivo', d.str('failureReason')),
    ],
  );
}

/// Linha de uma entrega: cliente, dia (atrasada a vermelho) e estado. Por
/// fazer, tem "Fazer entrega" sempre no mesmo sítio.
class DeliveryRow extends StatelessWidget {
  const DeliveryRow({
    super.key,
    required this.delivery,
    this.canDeliver = true,
  });

  final Json delivery;
  final bool canDeliver;

  @override
  Widget build(BuildContext context) {
    final d = delivery;
    final (label, tone, icon) = Labels.deliveryState(d);
    final late = Labels.lateDays(d) > 0;
    final open = GestaoApi.isOpen(d);
    return Panel(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: () => openDeliveryDetails(context, d, canDeliver: canDeliver),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      d.str('clientName', 'Cliente'),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  StatusPill(label, tone: tone, icon: icon),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                Labels.when(d),
                style: TextStyle(
                  color: late ? const Color(0xFFDC2626) : null,
                  fontWeight: late ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              if (open) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: canDeliver
                        ? () => markDelivered(context, d)
                        : null,
                    icon: const Icon(Icons.local_shipping_outlined, size: 18),
                    label: const Text('Fazer entrega'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
