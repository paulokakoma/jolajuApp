import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';
import 'motion.dart';

/// Barra de filtros de 56 px por cima de uma tabela. Da esquerda para a
/// direita: `Segmented` de estado, chips de filtro, a contagem de resultados
/// ([summary]) e a ação principal da página ([action]).
class FilterBar extends StatelessWidget {
  const FilterBar({
    super.key,
    this.leading = const [],
    this.summary,
    this.action,
  });

  final List<Widget> leading;
  final String? summary;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: JolajuSizes.filterBar),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x2),
        child: Row(
          children: [
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: JolajuSpacing.x2,
                runSpacing: JolajuSpacing.x2,
                children: leading,
              ),
            ),
            if (summary != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: JolajuSpacing.x3,
                ),
                child: Text(
                  summary!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ?action,
          ],
        ),
      ),
    );
  }
}

/// Chip de filtro da [FilterBar]. Ativo fica em `primary-container`; com
/// [hasMenu] mostra a seta de lista.
class FilterChipButton extends StatelessWidget {
  const FilterChipButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.active = false,
    this.hasMenu = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool active;
  final bool hasMenu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final scheme = theme.colorScheme;
    final fg = active ? scheme.onPrimaryContainer : tokens.textBody;

    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: JolajuRadius.allPill,
          child: AnimatedContainer(
            duration: JolajuMotion.of(context, JolajuMotion.fast),
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: JolajuSpacing.x3),
            decoration: BoxDecoration(
              color: active ? scheme.primaryContainer : scheme.surface,
              borderRadius: JolajuRadius.allPill,
              border: Border.all(
                color: active
                    ? scheme.primary.withValues(alpha: 0.3)
                    : tokens.borderDefault,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(color: fg),
                ),
                if (hasMenu) ...[
                  const SizedBox(width: 2),
                  Icon(Icons.expand_more_rounded, size: 16, color: fg),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
