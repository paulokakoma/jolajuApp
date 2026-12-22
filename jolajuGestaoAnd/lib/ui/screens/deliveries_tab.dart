import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/remote/gestao_api.dart';
import '../forms.dart';
import '../labels.dart';
import '../widgets/common.dart';

/// Entregas por dia: atribuir ou trocar entregador, remarcar e cancelar.
/// O que os entregadores fazem na app deles aparece aqui na sincronização.
class DeliveriesTab extends StatefulWidget {
  const DeliveriesTab({super.key});

  @override
  State<DeliveriesTab> createState() => _DeliveriesTabState();
}

class _DeliveriesTabState extends State<DeliveriesTab> {
  DateTime _day = DateTime.now();

  DateTime get _start => DateTime(_day.year, _day.month, _day.day);

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(
            children: [
              IconButton(
                onPressed: () => setState(
                  () => _day = _day.subtract(const Duration(days: 1)),
                ),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: TextButton(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _day,
                      firstDate: DateTime.now().subtract(
                        const Duration(days: 365),
                      ),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (picked != null) setState(() => _day = picked);
                  },
                  child: Text(
                    Formatters.date(_day) == Formatters.date(DateTime.now())
                        ? 'Hoje · ${Formatters.date(_day)}'
                        : Formatters.date(_day),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              IconButton(
                onPressed: () =>
                    setState(() => _day = _day.add(const Duration(days: 1))),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        Expanded(
          child: AsyncView<List<Json>>(
            key: ValueKey(_start),
            load: () => api.deliveries(
              from: _start,
              to: _start.add(const Duration(days: 1)),
            ),
            builder: (context, list, reload) {
              if (list.isEmpty) {
                return ListView(
                  children: const [
                    MessageView(
                      icon: Icons.event_available,
                      title: 'Sem entregas neste dia',
                      message: 'Crie uma encomenda em Mais › Encomendas.',
                    ),
                  ],
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) => _DeliveryCard(delivery: list[i]),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DeliveryCard extends StatelessWidget {
  const _DeliveryCard({required this.delivery});

  final Json delivery;

  @override
  Widget build(BuildContext context) {
    final status = delivery.str('status');
    // Por fazer e fora do prazo: "Expirada" / "A expirar" em destaque.
    final (label, tone, icon) =
        Labels.deadline(delivery) ?? Labels.delivery(status);
    final open = const {
      'PENDENTE',
      'EM_ROTA',
      'REMARCADA',
      'FALHADA',
    }.contains(status);
    final when =
        delivery.date('rescheduledFor') ?? delivery.date('scheduledFor');
    final courier = delivery.str('courierName');

    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                Formatters.time(when),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  delivery.str('clientName', 'Cliente'),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              StatusPill(label, tone: tone, icon: icon),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${delivery.str('code')} · ${courier.isEmpty ? 'Entregador por atribuir' : courier}',
            style: TextStyle(
              color: courier.isEmpty
                  ? AppTheme.warning
                  : AppTheme.textSecondary,
            ),
          ),
          if (delivery.str('failureReason').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              delivery.str('failureReason'),
              style: const TextStyle(color: AppTheme.textSecondary),
            ),
          ],
          if (open) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                if (status != 'FALHADA')
                  OutlinedButton.icon(
                    onPressed: () => assignCourier(context, delivery),
                    icon: const Icon(
                      Icons.person_pin_circle_outlined,
                      size: 18,
                    ),
                    label: Text(courier.isEmpty ? 'Atribuir' : 'Trocar'),
                  ),
                OutlinedButton.icon(
                  onPressed: () => rescheduleDelivery(context, delivery),
                  icon: const Icon(Icons.event_repeat, size: 18),
                  label: const Text('Remarcar'),
                ),
                TextButton(
                  onPressed: () => cancelDelivery(context, delivery),
                  child: const Text('Cancelar'),
                ),
              ],
            ),
          ],
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => editOrder(context, delivery.str('orderId')),
                child: const Text('Editar'),
              ),
              TextButton(
                onPressed: () => deleteOrder(
                  context,
                  orderId: delivery.str('orderId'),
                  code: delivery.str('code'),
                ),
                style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
                child: const Text('Apagar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
