import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(JolajuSpacing.x5),
  });

  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final scheme = theme.colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        // Com altura limitada (ex.: dentro de Expanded) o conteúdo ocupa o
        // espaço restante em vez de transbordar; sem limite, mede-se sozinho.
        final body = Padding(padding: padding, child: child);
        return Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: JolajuRadius.allLg,
            border: Border.all(color: tokens.borderSubtle),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null || trailing != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    JolajuSpacing.x5,
                    JolajuSpacing.x4,
                    JolajuSpacing.x5,
                    JolajuSpacing.x3,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (title != null)
                              Text(
                                title!,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: tokens.textStrong,
                                ),
                              ),
                            if (subtitle != null && subtitle!.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                subtitle!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: tokens.textMuted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      ?trailing,
                    ],
                  ),
                ),
              if (title != null || trailing != null)
                Divider(height: 1, color: tokens.borderSubtle),
              if (constraints.hasBoundedHeight) Flexible(child: body) else body,
            ],
          ),
        );
      },
    );
  }
}
