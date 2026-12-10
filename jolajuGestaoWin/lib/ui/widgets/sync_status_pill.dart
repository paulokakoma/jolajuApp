import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'sync_actions.dart';

import '../../core/theme/jolaju_theme.dart';
import '../../data/sync/sync_service.dart';

class SyncStatusPill extends StatelessWidget {
  const SyncStatusPill({
    super.key,
    required this.onOpenSync,
  });

  final VoidCallback onOpenSync;

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<SyncController>();
    final tokens = JolajuTokens.of(context);

    final hasAttention = sync.attentionCount > 0;
    final hasPending = sync.pendingCount > 0;
    final isOffline = sync.serverReachable == false;

    final Color bg;
    final Color fg;
    final IconData icon;
    final String label;
    final String semantics;

    if (sync.syncing) {
      bg = tokens.infoContainer;
      fg = tokens.onInfoContainer;
      icon = Icons.sync;
      label = 'A sincronizar...';
      semantics = 'Sincronização em curso';
    } else if (hasAttention) {
      bg = tokens.dangerContainer;
      fg = tokens.onDangerContainer;
      icon = Icons.sync_problem_outlined;
      label = '${sync.attentionCount} com atenção';
      semantics = '${sync.attentionCount} registos com atenção na sincronização';
    } else if (hasPending) {
      bg = tokens.warningContainer;
      fg = tokens.onWarningContainer;
      icon = Icons.cloud_upload_outlined;
      label = '${sync.pendingCount} por sincronizar';
      semantics = '${sync.pendingCount} alterações por sincronizar';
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

    return Semantics(
      button: true,
      label: semantics,
      child: Container(
        height: 36,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: JolajuRadius.allPill,
          border: Border.all(color: fg.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: onOpenSync,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(JolajuRadius.pill),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: JolajuSpacing.x3,
                  vertical: JolajuSpacing.x1 + 2,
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
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                  ],
                ),
              ),
            ),
            Container(width: 1, height: 18, color: fg.withValues(alpha: 0.2)),
            Tooltip(
              message: 'Sincronizar agora (Ctrl+R)',
              child: InkWell(
                onTap: sync.syncing
                    ? null
                    : () => syncWithLogin(context),
                borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(JolajuRadius.pill),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: JolajuSpacing.x2 + 2,
                    vertical: JolajuSpacing.x1 + 2,
                  ),
                  child: Icon(Icons.refresh_rounded, size: 16, color: fg),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
