import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';

enum SemanticTone { success, warning, danger, info, neutral, primary, aqua }

class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    required this.tone,
    this.icon,
    this.semanticsLabel,
  });

  final String label;
  final SemanticTone tone;
  final IconData? icon;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg, border) = switch (tone) {
      SemanticTone.success => (
          tokens.successContainer,
          tokens.onSuccessContainer,
          tokens.success.withValues(alpha: 0.35),
        ),
      SemanticTone.warning => (
          tokens.warningContainer,
          tokens.onWarningContainer,
          tokens.warning.withValues(alpha: 0.35),
        ),
      SemanticTone.danger => (
          tokens.dangerContainer,
          tokens.onDangerContainer,
          tokens.danger.withValues(alpha: 0.35),
        ),
      SemanticTone.info => (
          tokens.infoContainer,
          tokens.onInfoContainer,
          tokens.info.withValues(alpha: 0.35),
        ),
      SemanticTone.neutral => (
          tokens.neutralContainer,
          tokens.textBody,
          tokens.borderDefault,
        ),
      SemanticTone.primary => (
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
          scheme.primary.withValues(alpha: 0.3),
        ),
      SemanticTone.aqua => (
          tokens.aquaContainer,
          tokens.onAquaContainer,
          tokens.aquaInk.withValues(alpha: 0.35),
        ),
    };

    return Semantics(
      label: semanticsLabel ?? label,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: JolajuSpacing.x2 + 2,
          vertical: JolajuSpacing.x1,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: JolajuRadius.allPill,
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: JolajuSpacing.x1),
            ],
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.1,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class SyncStatusChip extends StatelessWidget {
  const SyncStatusChip({super.key, required this.syncStatus});

  final String syncStatus;

  @override
  Widget build(BuildContext context) {
    final upper = syncStatus.toUpperCase();
    return switch (upper) {
      'SINCRONIZADO' || 'ACEITE' => const StatusChip(
          label: 'Sincronizado',
          tone: SemanticTone.success,
          icon: Icons.check_circle_outline,
          semanticsLabel: 'Estado de sincronização: sincronizado',
        ),
      'ENVIADO' => const StatusChip(
          label: 'A sincronizar',
          tone: SemanticTone.info,
          icon: Icons.sync,
          semanticsLabel: 'Estado de sincronização: a sincronizar',
        ),
      'CONFLITO' => const StatusChip(
          label: 'Conflito',
          tone: SemanticTone.danger,
          icon: Icons.sync_problem_outlined,
          semanticsLabel: 'Estado de sincronização: conflito',
        ),
      'REJEITADO' => const StatusChip(
          label: 'Falha',
          tone: SemanticTone.danger,
          icon: Icons.error_outline,
          semanticsLabel: 'Estado de sincronização: falha',
        ),
      _ => const StatusChip(
          label: 'Local',
          tone: SemanticTone.warning,
          icon: Icons.schedule,
          semanticsLabel: 'Estado de sincronização: guardado localmente',
        ),
    };
  }
}
