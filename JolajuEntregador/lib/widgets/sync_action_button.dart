import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../state/auth_controller.dart';
import '../state/connectivity_controller.dart';
import '../state/delivery_controller.dart';

/// Sincroniza sem mostrar mensagens (depois de registar uma entrega). O
/// estado fica visível só na nuvem do canto superior direito.
Future<void> syncSilently(BuildContext context) async {
  final connectivity = context.read<ConnectivityController>();
  final auth = context.read<AuthController>();
  final deliveryController = context.read<DeliveryController>();
  final driverId = auth.currentDriver?.id;
  if (driverId == null || !await connectivity.refresh()) return;
  if (!await auth.ensureServerSession()) return;
  await deliveryController.sync(driverId: driverId);
}

Future<void> performSyncWithFeedback(BuildContext context) async {
  final connectivity = context.read<ConnectivityController>();
  final auth = context.read<AuthController>();
  final deliveryController = context.read<DeliveryController>();
  final messenger = ScaffoldMessenger.of(context);

  final isOnline = await connectivity.refresh();
  if (!context.mounted) return;

  // Sem rede não se mostra nenhum aviso: a nuvem continua a indicar que há
  // alterações por enviar.
  if (!isOnline) return;

  final driverId = auth.currentDriver?.id;
  if (driverId == null) return;
  // Quem entrou sem internet abre agora a sessão no servidor.
  if (!await auth.ensureServerSession()) {
    if (!context.mounted) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Não foi possível abrir a sessão no servidor. As alterações '
          'continuam guardadas neste telefone; termine a sessão e entre de '
          'novo com internet.',
        ),
        backgroundColor: AppTheme.warningAmber,
      ),
    );
    return;
  }
  final result = await deliveryController.sync(driverId: driverId);
  if (!context.mounted) return;

  messenger.hideCurrentSnackBar();

  if (result == null) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          deliveryController.errorMessage ?? 'Erro ao sincronizar dados.',
        ),
        backgroundColor: AppTheme.errorRed,
      ),
    );
    return;
  }

  final parts = <String>[
    '${result.pushedCount} enviada(s)',
    if (result.newDeliveriesCount > 0)
      '${result.newDeliveriesCount} nova(s) entrega(s)',
  ];

  messenger.showSnackBar(
    SnackBar(
      content: Text('Sistema sincronizado (${parts.join(' • ')})'),
      backgroundColor: AppTheme.successGreen,
    ),
  );
}

class SyncActionButton extends StatelessWidget {
  const SyncActionButton({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DeliveryController>();
    final unsynced = controller.unsyncedCount;

    return IconButton(
      tooltip: unsynced > 0
          ? '$unsynced alteração(ões) por sincronizar'
          : 'Sincronizado',
      onPressed: controller.isSyncing
          ? null
          : () => performSyncWithFeedback(context),
      icon: controller.isSyncing
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            )
          : Badge(
              isLabelVisible: unsynced > 0,
              label: Text('$unsynced'),
              backgroundColor: AppTheme.warningAmber,
              child: Icon(
                unsynced > 0
                    ? Icons.cloud_upload_outlined
                    : Icons.cloud_done_outlined,
                color: unsynced > 0 ? AppTheme.warningAmber : null,
              ),
            ),
    );
  }
}
