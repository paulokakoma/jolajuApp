import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../data/models/managed_user.dart';

/// Escolha de entregador a partir dos utilizadores com perfil Entregador
/// conhecidos neste computador (atualizados em cada sincronização).
Future<ManagedUser?> showCourierPicker(
  BuildContext context, {
  String? currentId,
  String title = 'Escolher entregador',
}) async {
  final couriers = await context.read<AppDependencies>().users.couriers();
  if (!context.mounted) return null;
  if (couriers.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Ainda não há conta de entregador. Crie-a no ecrã Equipa.',
        ),
      ),
    );
    return null;
  }
  // Há um só entregador: fica escolhido sem perguntar.
  if (couriers.length == 1) return couriers.single;
  return showDialog<ManagedUser>(
    context: context,
    builder: (dialogContext) {
      final tokens = JolajuTokens.of(dialogContext);
      return AlertDialog(
        scrollable: true,
        title: Text(title),
        content: SizedBox(
          width: JolajuSizes.dialogSm,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final courier in couriers)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 16,
                    child: Text(
                      courier.fullName.isEmpty
                          ? '?'
                          : courier.fullName[0].toUpperCase(),
                    ),
                  ),
                  title: Text(courier.fullName),
                  subtitle: Text(
                    courier.username,
                    style: TextStyle(color: tokens.textMuted),
                  ),
                  trailing: courier.id == currentId
                      ? Icon(Icons.check_rounded, color: tokens.success)
                      : null,
                  onTap: () => Navigator.of(dialogContext).pop(courier),
                ),
            ],
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      );
    },
  );
}
