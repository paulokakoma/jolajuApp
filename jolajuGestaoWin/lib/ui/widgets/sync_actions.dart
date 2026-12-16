import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_controller.dart';
import '../../data/sync/sync_service.dart';
import 'jolaju_snackbar.dart';

/// Garante sessão no servidor sem abrir o ecrã de login: volta a entrar
/// sozinho com as credenciais do último login. Devolve `true` se ficou online.
Future<bool> ensureOnline(BuildContext context) =>
    context.read<AuthController>().tryGoOnline();

/// Sincroniza agora, sem pedir login nem mostrar avisos de ligação.
///
/// Sem servidor, os registos ficam neste computador e o estado aparece só na
/// pílula de sincronização da topbar. Só se mostra uma mensagem quando a
/// sincronização correu e há algo a dizer (enviados, recusados, conflitos).
Future<SyncOutcome?> syncWithLogin(BuildContext context) async {
  final sync = context.read<SyncController>();
  await ensureOnline(context);
  if (!context.mounted) return null;
  final outcome = await sync.syncNow();
  if (!context.mounted || outcome == null) return outcome;
  if (outcome.needsLogin || outcome.unavailable) return outcome;
  showJolajuSnack(
    context,
    outcome.message,
    icon: Icons.cloud_done_outlined,
  );
  return outcome;
}
