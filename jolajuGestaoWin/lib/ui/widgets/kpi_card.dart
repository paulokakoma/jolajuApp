import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';

class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.title,
    required this.value,
    required this.icon,
    this.subtitle,
    this.accentColor,
    this.containerColor,
    this.footer,
    this.onTap,
  });

  final String title;
  final String value;
  final String? subtitle;
  final IconData icon;
  final Color? accentColor;
  final Color? containerColor;

  /// Conteúdo opcional por baixo do subtítulo (ex.: barra de progresso).
  final Widget? footer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final scheme = theme.colorScheme;
    final fg = accentColor ?? scheme.primary;
    final bg = containerColor ?? scheme.primaryContainer;

    final card = Container(
      padding: const EdgeInsets.all(JolajuSpacing.x5),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: JolajuRadius.allLg,
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: JolajuRadius.allMd,
                ),
                child: Icon(icon, size: 20, color: fg),
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x3),
          Text(
            value,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: tokens.textStrong,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: JolajuSpacing.x1),
            Text(
              subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.textMuted,
              ),
            ),
          ],
          if (footer != null) ...[
            const SizedBox(height: JolajuSpacing.x3),
            footer!,
          ],
        ],
      ),
    );

    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: JolajuRadius.allLg,
        child: card,
      ),
    );
  }
}
