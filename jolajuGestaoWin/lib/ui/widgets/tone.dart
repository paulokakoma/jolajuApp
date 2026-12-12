import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';

/// Tom semântico. Cada um tem quatro peças: a cor, o contentor, a borda e o
/// texto forte sobre o contentor.
enum SemanticTone { success, warning, danger, info, neutral, primary, aqua }

/// As quatro peças de um [SemanticTone] no tema atual.
class ToneColors {
  const ToneColors({
    required this.base,
    required this.container,
    required this.border,
    required this.strong,
  });

  /// Cor do estado: ícones, pontos, barras.
  final Color base;
  final Color container;
  final Color border;

  /// Texto sobre [container].
  final Color strong;

  static ToneColors of(BuildContext context, SemanticTone tone) {
    final tokens = JolajuTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    return switch (tone) {
      SemanticTone.success => ToneColors(
        base: tokens.success,
        container: tokens.successContainer,
        border: tokens.success.withValues(alpha: 0.35),
        strong: tokens.onSuccessContainer,
      ),
      SemanticTone.warning => ToneColors(
        base: tokens.warning,
        container: tokens.warningContainer,
        border: tokens.warning.withValues(alpha: 0.35),
        strong: tokens.onWarningContainer,
      ),
      SemanticTone.danger => ToneColors(
        base: tokens.danger,
        container: tokens.dangerContainer,
        border: tokens.danger.withValues(alpha: 0.35),
        strong: tokens.onDangerContainer,
      ),
      SemanticTone.info => ToneColors(
        base: tokens.info,
        container: tokens.infoContainer,
        border: tokens.info.withValues(alpha: 0.35),
        strong: tokens.onInfoContainer,
      ),
      SemanticTone.neutral => ToneColors(
        base: tokens.neutral,
        container: tokens.neutralContainer,
        border: tokens.borderDefault,
        strong: tokens.textBody,
      ),
      SemanticTone.primary => ToneColors(
        base: scheme.primary,
        container: scheme.primaryContainer,
        border: scheme.primary.withValues(alpha: 0.3),
        strong: scheme.onPrimaryContainer,
      ),
      SemanticTone.aqua => ToneColors(
        base: tokens.aqua,
        container: tokens.aquaContainer,
        border: tokens.aquaInk.withValues(alpha: 0.35),
        strong: tokens.onAquaContainer,
      ),
    };
  }
}
