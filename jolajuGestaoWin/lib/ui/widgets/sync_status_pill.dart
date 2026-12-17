import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'sync_actions.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../data/sync/sync_service.dart';

class SyncStatusPill extends StatelessWidget {
  const SyncStatusPill({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncController>();
    final auth = context.watch<AuthController>();
    final tokens = JolajuTokens.of(context);

    final hasAttention = sync.attentionCount > 0;
    final hasPending = sync.pendingCount > 0;
    final isOffline = sync.serverReachable == false;
    final localSession = auth.session?.offline == true;

    final Color bg;
    final Color fg;
    final IconData icon;
    final String label;
    final String semantics;

    if (sync.syncing) {
      bg = tokens.infoContainer;
      fg = tokens.onInfoContainer;
      icon = Icons.sync;
      label = 'A sincronizar…';
      semantics = 'Sincronização em curso';
    } else if (hasAttention) {
      bg = tokens.dangerContainer;
      fg = tokens.onDangerContainer;
      icon = Icons.sync_problem_outlined;
      label = '${sync.attentionCount} com atenção';
      semantics =
          '${sync.attentionCount} registos com atenção na sincronização';
    } else if (hasPending) {
      bg = tokens.warningContainer;
      fg = tokens.onWarningContainer;
      icon = Icons.cloud_upload_outlined;
      label = '${sync.pendingCount} por sincronizar';
      semantics = '${sync.pendingCount} alterações por sincronizar';
    } else if (localSession) {
      bg = tokens.neutralContainer;
      fg = tokens.textBody;
      icon = Icons.cloud_off_outlined;
      label = 'Modo local';
      semantics = 'Sessão local. As alterações ficam neste computador.';
    } else if (isOffline) {
      bg = tokens.neutralContainer;
      fg = tokens.textBody;
      icon = Icons.cloud_off_outlined;
      label = 'Sem ligação';
      semantics = 'Modo offline: alterações guardadas neste dispositivo';
    } else if (sync.serverReachable == true) {
      bg = tokens.successContainer;
      fg = tokens.onSuccessContainer;
      icon = Icons.cloud_done_outlined;
      label = 'Sincronizado';
      semantics = 'Ligado e sincronizado';
    } else {
      bg = tokens.surfaceSunken;
      fg = tokens.textBody;
      icon = Icons.sync_outlined;
      label = 'Sincronizar';
      semantics = 'Estado de sincronização local';
    }

    // Um clique sincroniza (não abre o ecrã de sincronização).
    return Semantics(
      button: true,
      label: semantics,
      child: Tooltip(
        message: auth.notice ?? 'Sincronizar agora (Ctrl+R)',
        child: Material(
          color: bg,
          shape: StadiumBorder(
            side: BorderSide(color: fg.withValues(alpha: 0.25)),
          ),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: sync.syncing ? null : () => syncWithLogin(context),
            child: AnimatedSize(
              duration: const Duration(milliseconds: 180),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: JolajuSpacing.x3,
                  vertical: JolajuSpacing.x2,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (sync.syncing)
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: fg,
                        ),
                      )
                    else
                      Icon(icon, size: 16, color: fg),
                    const SizedBox(width: JolajuSpacing.x2),
                    Text(
                      label,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
