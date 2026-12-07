import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../data/models/delivery.dart';
import '../state/delivery_controller.dart';
import '../widgets/connection_status_banner.dart';
import '../widgets/delivery_card.dart';
import '../widgets/sync_action_button.dart';
import 'delivery_detail_screen.dart';

class DeliveriesScreen extends StatefulWidget {
  const DeliveriesScreen({super.key});

  @override
  State<DeliveriesScreen> createState() => _DeliveriesScreenState();
}

class _DeliveriesScreenState extends State<DeliveriesScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Delivery> _applyFilters(List<Delivery> items) {
    final query = _searchQuery.trim().toLowerCase();
    return items.where((delivery) {
      if (delivery.status != DeliveryStatus.pendente) return false;

      if (query.isEmpty) return true;
      return delivery.nomeCliente.toLowerCase().contains(query) ||
          delivery.telefone.toLowerCase().contains(query) ||
          delivery.quadra.toLowerCase().contains(query) ||
          delivery.enderecoFormatado.toLowerCase().contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DeliveryController>();
    final filtered = _applyFilters(controller.pendingDeliveries);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Entregas'),
        actions: const [SyncActionButton()],
      ),
      body: Column(
        children: [
          const ConnectionStatusBanner(),
          if (controller.unsyncedCount > 0)
            Container(
              width: double.infinity,
              color: AppTheme.warningBg,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.cloud_upload_outlined,
                    size: 18,
                    color: AppTheme.warningAmber,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${controller.unsyncedCount} alteração(ões) pendente(s) de sincronização',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _searchQuery = value),
              decoration: InputDecoration(
                hintText: 'Pesquisar por cliente, telefone ou quadra...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: controller.isLoading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: () => performSyncWithFeedback(context),
                    child: filtered.isEmpty
                        ? ListView(
                            children: const [
                              SizedBox(height: 80),
                              Icon(
                                Icons.inbox_outlined,
                                size: 48,
                                color: AppTheme.textSecondary,
                              ),
                              SizedBox(height: 10),
                              Center(
                                child: Text(
                                  'Nenhuma entrega encontrada.',
                                  style: TextStyle(
                                    color: AppTheme.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final delivery = filtered[index];
                              return DeliveryCard(
                                delivery: delivery,
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => DeliveryDetailScreen(
                                        deliveryId: delivery.id,
                                      ),
                                    ),
                                  );
                                },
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
