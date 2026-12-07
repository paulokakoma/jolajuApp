import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../data/models/delivery.dart';
import '../state/delivery_controller.dart';
import '../widgets/connection_status_banner.dart';
import '../widgets/delivery_card.dart';
import '../widgets/sync_action_button.dart';
import 'delivery_detail_screen.dart';

enum _HistoryFilter {
  todas('Todas'),
  entregues('Entregues'),
  naoRealizadas('Não realizadas'),
  galaoesRecolhidos('Garrafões recolhidos');

  const _HistoryFilter(this.label);
  final String label;
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _searchController = TextEditingController();
  _HistoryFilter _selectedFilter = _HistoryFilter.todas;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Delivery> _applyFilters(List<Delivery> items) {
    final query = _searchQuery.trim().toLowerCase();
    return items.where((delivery) {
      final matchesStatus = switch (_selectedFilter) {
        _HistoryFilter.todas => true,
        _HistoryFilter.entregues => delivery.status == DeliveryStatus.entregue,
        _HistoryFilter.naoRealizadas =>
          delivery.status == DeliveryStatus.naoRealizada,
        _HistoryFilter.galaoesRecolhidos =>
          delivery.status == DeliveryStatus.entregue &&
              delivery.garrafaoVazioRecolhido &&
              delivery.qtdGarrafoesVaziosRecolhidos > 0,
      };
      if (!matchesStatus) return false;

      if (query.isEmpty) return true;
      return delivery.nomeCliente.toLowerCase().contains(query) ||
          delivery.telefone.toLowerCase().contains(query) ||
          delivery.enderecoFormatado.toLowerCase().contains(query) ||
          (delivery.motivoNaoRealizacao?.toLowerCase().contains(query) ??
              false);
    }).toList();
  }

  String _formatDateTime(DateTime? dateTime) {
    if (dateTime == null) return 'Sem data';
    final day = dateTime.day.toString().padLeft(2, '0');
    final month = dateTime.month.toString().padLeft(2, '0');
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');
    return '$day/$month às $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DeliveryController>();
    final historyItems = _applyFilters(controller.historyDeliveries);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Histórico de Entregas'),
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
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.softAqua,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.cardBorder),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _HistoryStat(
                    label: 'Entregues',
                    value: '${controller.deliveredCount}',
                    color: AppTheme.successGreen,
                  ),
                  _HistoryStat(
                    label: 'Não realizadas',
                    value: '${controller.notDeliveredCount}',
                    color: AppTheme.errorRed,
                  ),
                  _HistoryStat(
                    label: 'Vazios recolhidos',
                    value: '${controller.totalEmptyBottlesCollected}',
                    color: AppTheme.primaryBlue,
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _searchQuery = value),
              decoration: InputDecoration(
                hintText: 'Pesquisar histórico por cliente ou motivo...',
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
          SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemBuilder: (context, index) {
                final filter = _HistoryFilter.values[index];
                return ChoiceChip(
                  label: Text(filter.label),
                  selected: _selectedFilter == filter,
                  onSelected: (_) {
                    setState(() => _selectedFilter = filter);
                  },
                );
              },
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemCount: _HistoryFilter.values.length,
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => performSyncWithFeedback(context),
              child: historyItems.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 80),
                        Center(
                          child: Text(
                            'Ainda não há registos no histórico.',
                            style: TextStyle(
                              color: AppTheme.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                      itemCount: historyItems.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final delivery = historyItems[index];
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(
                                left: 4,
                                bottom: 4,
                              ),
                              child: Text(
                                _formatDateTime(delivery.atualizadoEm),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ),
                            DeliveryCard(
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
                            ),
                          ],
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

class _HistoryStat extends StatelessWidget {
  const _HistoryStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}
