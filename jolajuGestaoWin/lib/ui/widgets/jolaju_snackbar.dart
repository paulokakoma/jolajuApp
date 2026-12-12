import 'package:material_ui/material_ui.dart';

/// Confirmação curta de uma ação concluída, no fundo do ecrã, durante cerca
/// de 4 segundos. No máximo uma ação, normalmente "Anular".
///
/// Guardar sem ligação também é sucesso: use [offline] para dizer que o
/// registo fica neste dispositivo até haver ligação.
void showJolajuSnack(
  BuildContext context,
  String message, {
  IconData icon = Icons.check_circle_outline_rounded,
  bool offline = false,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final scheme = Theme.of(context).colorScheme;
  final text = offline
      ? 'Guardado neste dispositivo. Será sincronizado quando houver ligação.'
      : message;
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 4),
      content: Row(
        children: [
          Icon(
            offline ? Icons.cloud_done_outlined : icon,
            size: 20,
            color: scheme.onInverseSurface,
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
      action: actionLabel != null && onAction != null
          ? SnackBarAction(label: actionLabel, onPressed: onAction)
          : null,
    ),
  );
}
