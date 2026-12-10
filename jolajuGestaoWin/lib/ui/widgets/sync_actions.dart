import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_controller.dart';
import '../../data/sync/sync_service.dart';
import '../screens/login_screen.dart';

/// Abre o ecrã de login por cima da app. Devolve `true` se entrou com sessão
/// online (a sessão offline não permite sincronizar).
Future<bool> showLoginForSync(BuildContext context) async {
  final ok = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => const LoginScreen(popOnSuccess: true),
    ),
  );
  if (!context.mounted || ok != true) return false;
  return context.read<AuthController>().session?.offline != true;
}

/// Sincroniza agora; se não houver sessão, pede login e tenta de novo.
/// Mostra o resultado numa snackbar e devolve-o.
Future<SyncOutcome?> syncWithLogin(BuildContext context) async {
  final sync = context.read<SyncController>();
  var outcome = await sync.syncNow();
  if (!context.mounted) return outcome;
  if (outcome?.needsLogin == true) {
    if (!await showLoginForSync(context) || !context.mounted) {
      return outcome;
    }
    outcome = await sync.syncNow();
    if (!context.mounted) return outcome;
  }
  final message =
      outcome?.message ?? sync.lastError ?? 'Sincronização terminada.';
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  return outcome;
}
