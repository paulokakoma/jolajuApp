import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';
import 'tone.dart';

/// Aviso dentro da página para estados que duram: sem ligação, conflitos,
/// contas a vencer, falta de permissão. A frase começa pelo facto em negrito
/// ([lead]) e termina com a consequência ou o próximo passo ([message]).
///
/// Para confirmações momentâneas use `showJolajuSnack`.
class JolajuBanner extends StatelessWidget {
  const JolajuBanner({
    super.key,
    required this.tone,
    required this.icon,
    required this.message,
    this.lead,
    this.actionLabel,
    this.onAction,
  });

  final SemanticTone tone;
  final IconData icon;
  final String? lead;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = ToneColors.of(context, tone);
    final style = theme.textTheme.bodyMedium?.copyWith(color: colors.strong);

    return Semantics(
      liveRegion: tone == SemanticTone.danger,
      container: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: JolajuSpacing.x4,
          vertical: JolajuSpacing.x3,
        ),
        decoration: BoxDecoration(
          color: colors.container,
          borderRadius: JolajuRadius.allMd,
          border: Border.all(color: colors.border),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: colors.strong),
            const SizedBox(width: JolajuSpacing.x3),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    if (lead != null)
                      TextSpan(
                        text: '$lead ',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    TextSpan(text: message),
                  ],
                ),
                style: style,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(width: JolajuSpacing.x3),
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: colors.strong,
                  minimumSize: const Size(0, 32),
                  textStyle: theme.textTheme.labelLarge?.copyWith(
                    decoration: TextDecoration.underline,
                  ),
                ),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
