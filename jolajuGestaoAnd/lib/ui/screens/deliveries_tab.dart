import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../data/remote/gestao_api.dart';
import '../delivery_details.dart';
import '../widgets/common.dart';
import '../widgets/paged.dart';

/// Entregas: por fazer (só a próxima de cada cliente, da mais antiga para a
/// mais recente; as atrasadas a vermelho) e feitas nos últimos 30 dias.
class DeliveriesTab extends StatefulWidget {
  const DeliveriesTab({super.key});

  @override
  State<DeliveriesTab> createState() => _DeliveriesTabState();
}

class _DeliveriesTabState extends State<DeliveriesTab> {
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Por fazer')),
                ButtonSegment(value: true, label: Text('Feitas')),
              ],
              selected: {_done},
              onSelectionChanged: (v) => setState(() => _done = v.first),
            ),
          ),
        ),
        Expanded(
          child: AsyncView<List<Json>>(
            key: ValueKey(_done),
            load: _done ? api.doneDeliveries : api.nextDeliveries,
            builder: (context, list, reload) {
              if (list.isEmpty) {
                return ListView(
                  children: [
                    MessageView(
                      icon: Icons.event_available,
                      title: _done
                          ? 'Nenhuma entrega feita nos últimos 30 dias'
                          : 'Nenhuma entrega por fazer',
                    ),
                  ],
                );
              }
              return PagedList<Json>(
                items: list,
                padding: const EdgeInsets.all(16),
                itemBuilder: (context, d) => DeliveryRow(delivery: d),
              );
            },
          ),
        ),
      ],
    );
  }
}
