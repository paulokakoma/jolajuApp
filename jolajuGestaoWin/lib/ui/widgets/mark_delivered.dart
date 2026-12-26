import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/errors/app_exception.dart';
import '../../data/models/delivery.dart';
import 'confirm_dialog.dart';
import 'jolaju_snackbar.dart';

/// Entrega ainda por fazer (pode ser marcada como entregue).
bool isOpenDelivery(Delivery d) =>
    d.status != DeliveryStatus.concluida &&
    d.status != DeliveryStatus.parcial &&
    d.status != DeliveryStatus.cancelada;

/// Confirma e marca [delivery] como entregue. Devolve `true` se ficou feita.
Future<bool> confirmMarkDelivered(
  BuildContext context,
  Delivery delivery,
) async {
  final ok = await showConfirmDialog(
    context,
    title: 'Fazer a entrega?',
    message: '${delivery.code} · ${delivery.clientName}',
    confirmLabel: 'Fazer entrega',
  );
  if (!ok || !context.mounted) return false;
  final deps = context.read<AppDependencies>();
  try {
    await deps.deliveries.markDelivered(delivery);
    await deps.sync.refreshCounts();
    if (context.mounted) {
      showJolajuSnack(context, '${delivery.code} marcada como entregue.');
    }
    return true;
  } on AppException catch (e) {
    if (context.mounted) {
      showJolajuSnack(context, e.message, icon: Icons.error_outline_rounded);
    }
    return false;
  }
}

/// Escolhe o novo dia (e o motivo) e remarca [delivery]. Devolve `true` se
/// ficou remarcada.
Future<bool> rescheduleDelivery(BuildContext context, Delivery delivery) async {
  final now = DateTime.now();
  final date = await showDatePicker(
    context: context,
    initialDate: now.add(const Duration(days: 1)),
    firstDate: now,
    lastDate: now.add(const Duration(days: 365)),
    helpText: 'Novo dia da entrega',
  );
  if (date == null || !context.mounted) return false;
  final reasonCtrl = TextEditingController();
  final reason = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Motivo da remarcação'),
      content: TextField(
        controller: reasonCtrl,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Motivo *',
          hintText: 'Ex.: cliente pediu para amanhã',
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            final text = reasonCtrl.text.trim();
            if (text.isNotEmpty) Navigator.of(dialogContext).pop(text);
          },
          child: const Text('Remarcar'),
        ),
      ],
    ),
  );
  reasonCtrl.dispose();
  if (reason == null || !context.mounted) return false;
  final local = delivery.scheduledAt.toLocal();
  try {
    await context.read<AppDependencies>().deliveries.changeStatus(
      delivery,
      DeliveryStatus.remarcada,
      notes: reason,
      rescheduledFor: DateTime(
        date.year,
        date.month,
        date.day,
        local.hour,
        local.minute,
      ),
    );
    if (context.mounted) {
      showJolajuSnack(context, '${delivery.code} remarcada.');
    }
    return true;
  } on AppException catch (e) {
    if (context.mounted) {
      showJolajuSnack(context, e.message, icon: Icons.error_outline_rounded);
    }
    return false;
  }
}
