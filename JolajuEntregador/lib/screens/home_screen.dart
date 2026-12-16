import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../data/models/delivery.dart';
import '../state/auth_controller.dart';
import '../state/delivery_controller.dart';
import '../widgets/delivery_card.dart';
import '../widgets/sync_action_button.dart';
import 'delivery_detail_screen.dart';

enum _HomeSummary {
  pending(
    'Por efetuar',
    'Entregas que aguardam atendimento',
    Icons.local_shipping_outlined,
    AppTheme.warningAmber,
    AppTheme.warningBg,
  ),
  delivered(
    'Entregas feitas',
    'Entregas concluídas com sucesso',
    Icons.check_circle_outline_rounded,
    AppTheme.successGreen,
    AppTheme.successBg,
  ),
  notDelivered(
    'Não realizadas',
    'Tentativas sem conclusão',
    Icons.cancel_outlined,
    AppTheme.errorRed,
    AppTheme.errorBg,
  ),
  bottlesCollected(
    'Garrafões recolhidos',
    'Galões devolvidos pelos clientes',
    Icons.water_drop_outlined,
    AppTheme.primaryBlue,
    AppTheme.softAqua,
  );

  const _HomeSummary(
    this.title,
    this.description,
    this.icon,
    this.color,
    this.backgroundColor,
  );

  final String title;
  final String description;
  final IconData icon;
  final Color color;
  final Color backgroundColor;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onGoToDeliveries});

  final VoidCallback onGoToDeliveries;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  _HomeSummary? _selectedSummary;

  String _formatLastSync(DateTime? lastSync) {
    if (lastSync == null) return 'Ainda não sincronizado';
    final day = lastSync.day.toString().padLeft(2, '0');
    final month = lastSync.month.toString().padLeft(2, '0');
    final hour = lastSync.hour.toString().padLeft(2, '0');
    final minute = lastSync.minute.toString().padLeft(2, '0');
    return '$day/$month às $hour:$minute';
  }

  String _formatCollectionDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  String _formatCollectionDateTime(DateTime? date) {
    if (date == null) return 'Sem data registada';
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$day/$month/${date.year} às $hour:$minute';
  }

  Future<void> _showProfileSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Consumer<AuthController>(
        builder: (ctx, auth, _) {
          final driver = auth.currentDriver;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    driver?.nome ?? 'Entregador',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    [
                      driver?.username ?? '',
                      driver?.telefone ?? '',
                    ].where((t) => t.trim().isNotEmpty).join(' • '),
                    style: const TextStyle(
                      fontSize: 13.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const Divider(height: 24),
                  if (auth.biometricHardwareAvailable)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Login por biometria'),
                      subtitle: const Text(
                        'Permitir entrada rápida com impressão digital/rosto',
                      ),
                      value: auth.biometricEnabled,
                      onChanged: (value) async {
                        await auth.toggleBiometricForCurrentDriver(value);
                      },
                    ),
                  if (auth.errorMessage != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      auth.errorMessage!,
                      style: const TextStyle(
                        color: AppTheme.errorRed,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.errorRed,
                      side: const BorderSide(color: AppTheme.errorRed),
                    ),
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      context.read<DeliveryController>().clear();
                      await auth.logout();
                    },
                    icon: const Icon(Icons.logout_rounded),
                    label: const Text('Terminar sessão'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showCollectionDetails(EmptyBottleCollection collection) async {
    final reason = collection.reason?.trim();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Detalhes da recolha',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              _CollectionDetailRow(label: 'Galão', value: collection.code),
              _CollectionDetailRow(
                label: 'Cliente',
                value: collection.clientName,
              ),
              _CollectionDetailRow(
                label: 'Data da recolha',
                value: _formatCollectionDateTime(collection.collectedAt),
              ),
              const SizedBox(height: 8),
              const Text(
                'Motivo / observação',
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                reason == null || reason.isEmpty
                    ? 'Sem observações registadas para esta entrega.'
                    : reason,
                style: const TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final driver = context.watch<AuthController>().currentDriver;
    final deliveryController = context.watch<DeliveryController>();
    final selectedSummary = _selectedSummary;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: selectedSummary?.color,
        foregroundColor: selectedSummary == null
            ? AppTheme.textPrimary
            : Colors.white,
        leading: selectedSummary == null
            ? null
            : IconButton(
                tooltip: 'Voltar ao resumo',
                onPressed: () => setState(() => _selectedSummary = null),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
        title: selectedSummary == null
            // Logo oficial do kit de marca, no lugar da gota.
            ? Image.asset(
                'assets/branding/logo.png',
                height: 36,
                fit: BoxFit.contain,
                alignment: Alignment.centerLeft,
                semanticLabel: 'Jolaju',
              )
            : Text(
                selectedSummary.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
        actions: [
          const SyncActionButton(),
          IconButton(
            tooltip: 'Perfil do entregador',
            onPressed: () => _showProfileSheet(context),
            icon: const Icon(Icons.account_circle_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: selectedSummary == null
                ? ListView(
                    key: const ValueKey('dashboard'),
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [AppTheme.deepNavy, AppTheme.primaryBlue],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.account_circle_outlined,
                                  color: Colors.white,
                                  size: 26,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        driver?.nome ?? 'Entregador',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Divider(
                              height: 1,
                              color: Colors.white.withValues(alpha: 0.24),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Icon(
                                  Icons.sync_rounded,
                                  size: 16,
                                  color: Colors.white70,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    deliveryController.unsyncedCount == 0
                                        ? 'Última sincronização: ${_formatLastSync(deliveryController.lastSyncAt)}'
                                        : '${deliveryController.unsyncedCount} alteração(ões) por sincronizar',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      // Alerta em destaque: entregas que expiram hoje ou já
                      // expiraram (prazo: 23:59 do dia agendado).
                      if (deliveryController.expiredCount > 0 ||
                          deliveryController.expiringCount > 0) ...[
                        const SizedBox(height: 16),
                        _PrazoAlert(
                          expired: deliveryController.expiredCount,
                          expiring: deliveryController.expiringCount,
                          onTap: widget.onGoToDeliveries,
                        ),
                      ],
                      const SizedBox(height: 20),
                      const Text(
                        'Resumo das entregas',
                        style: TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      GridView.count(
                        crossAxisCount: 2,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: 1.55,
                        children: [
                          _DeliveryMetricCard(
                            label: 'Por efetuar',
                            value: deliveryController.pendingCount,
                            icon: Icons.local_shipping_outlined,
                            color: AppTheme.warningAmber,
                            backgroundColor: AppTheme.warningBg,
                            isLoading: deliveryController.isLoading,
                            onTap: () => setState(
                              () => _selectedSummary = _HomeSummary.pending,
                            ),
                          ),
                          _DeliveryMetricCard(
                            label: 'Entregas feitas',
                            value: deliveryController.deliveredCount,
                            icon: Icons.check_circle_outline_rounded,
                            color: AppTheme.successGreen,
                            backgroundColor: AppTheme.successBg,
                            isLoading: deliveryController.isLoading,
                            onTap: () => setState(
                              () => _selectedSummary = _HomeSummary.delivered,
                            ),
                          ),
                          _DeliveryMetricCard(
                            label: 'Não realizadas',
                            value: deliveryController.notDeliveredCount,
                            icon: Icons.cancel_outlined,
                            color: AppTheme.errorRed,
                            backgroundColor: AppTheme.errorBg,
                            isLoading: deliveryController.isLoading,
                            onTap: () => setState(
                              () =>
                                  _selectedSummary = _HomeSummary.notDelivered,
                            ),
                          ),
                          _DeliveryMetricCard(
                            label: 'Garrafões recolhidos',
                            value:
                                deliveryController.totalEmptyBottlesCollected,
                            icon: Icons.water_drop_outlined,
                            color: AppTheme.primaryBlue,
                            backgroundColor: AppTheme.softAqua,
                            isLoading: deliveryController.isLoading,
                            onTap: () => setState(
                              () => _selectedSummary =
                                  _HomeSummary.bottlesCollected,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: widget.onGoToDeliveries,
                        icon: const Icon(Icons.arrow_forward_rounded),
                        label: const Text('Ver entregas por efetuar'),
                      ),
                    ],
                  )
                : _buildSummaryDetails(
                    context,
                    deliveryController,
                    selectedSummary,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryDetails(
    BuildContext context,
    DeliveryController controller,
    _HomeSummary summary,
  ) {
    final deliveries = switch (summary) {
      _HomeSummary.pending => controller.pendingDeliveries,
      _HomeSummary.delivered =>
        controller.historyDeliveries
            .where((delivery) => delivery.status == DeliveryStatus.entregue)
            .toList(),
      _HomeSummary.notDelivered =>
        controller.historyDeliveries
            .where((delivery) => delivery.status == DeliveryStatus.naoRealizada)
            .toList(),
      _HomeSummary.bottlesCollected => const <Delivery>[],
    };
    final collections = controller.emptyBottleCollections;
    final count = switch (summary) {
      _HomeSummary.pending => controller.pendingCount,
      _HomeSummary.delivered => controller.deliveredCount,
      _HomeSummary.notDelivered => controller.notDeliveredCount,
      _HomeSummary.bottlesCollected => controller.totalEmptyBottlesCollected,
    };
    final hasNoItems = summary == _HomeSummary.bottlesCollected
        ? collections.isEmpty
        : deliveries.isEmpty;

    return ListView(
      key: ValueKey(summary),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: summary.backgroundColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: summary.color.withValues(alpha: 0.18)),
          ),
          child: Row(
            children: [
              Icon(summary.icon, color: summary.color, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary.description,
                      style: TextStyle(
                        color: summary.color,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$count',
                      style: TextStyle(
                        color: summary.color,
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        height: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (controller.isLoading)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (hasNoItems)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                summary == _HomeSummary.pending
                    ? 'Não há entregas por efetuar.'
                    : summary == _HomeSummary.bottlesCollected
                    ? 'Ainda não há galões recolhidos.'
                    : 'Não há registos nesta categoria.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          )
        else if (summary == _HomeSummary.bottlesCollected)
          ...collections.map(
            (collection) => Card(
              child: ListTile(
                onTap: () => _showCollectionDetails(collection),
                leading: CircleAvatar(
                  backgroundColor: summary.backgroundColor,
                  child: Icon(summary.icon, color: summary.color),
                ),
                title: Text(
                  collection.code,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text('Cliente: ${collection.clientName}'),
                trailing: collection.collectedAt == null
                    ? null
                    : Text(
                        _formatCollectionDate(collection.collectedAt!),
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12,
                        ),
                      ),
              ),
            ),
          )
        else
          ...deliveries.map(
            (delivery) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DeliveryCard(
                delivery: delivery,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          DeliveryDetailScreen(deliveryId: delivery.id),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}

class _DeliveryMetricCard extends StatelessWidget {
  const _DeliveryMetricCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.backgroundColor,
    required this.isLoading,
    required this.onTap,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;
  final Color backgroundColor;
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: backgroundColor,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(icon, size: 19, color: color),
                  ),
                  if (isLoading)
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: color,
                      ),
                    )
                  else
                    Text(
                      '$value',
                      style: TextStyle(
                        color: color,
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CollectionDetailRow extends StatelessWidget {
  const _CollectionDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 116,
            child: Text(
              label,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PrazoAlert extends StatelessWidget {
  const _PrazoAlert({
    required this.expired,
    required this.expiring,
    required this.onTap,
  });

  final int expired;
  final int expiring;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final urgent = expired > 0;
    final color = urgent ? AppTheme.errorRed : const Color(0xFFC2410C);
    final bg = urgent ? AppTheme.errorBg : const Color(0xFFFFEDD5);
    final lines = [
      if (expired > 0)
        expired == 1 ? '1 entrega expirada' : '$expired entregas expiradas',
      if (expiring > 0)
        expiring == 1
            ? '1 entrega expira hoje'
            : '$expiring entregas expiram hoje',
    ];
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: 0.5)),
          ),
          child: Row(
            children: [
              Icon(
                urgent ? Icons.event_busy_rounded : Icons.alarm_rounded,
                color: color,
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  lines.join('\n'),
                  style: TextStyle(
                    color: color,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: color),
            ],
          ),
        ),
      ),
    );
  }
}
