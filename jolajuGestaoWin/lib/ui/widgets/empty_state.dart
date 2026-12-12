import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';

/// Estado vazio: diz o que falta e qual é o primeiro passo. A frase fala do
/// trabalho, não do sistema. Numa pesquisa sem resultados use
/// [EmptyState.noResults], com "Limpar filtros" em vez de criar.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.actionIcon = Icons.add_rounded,
  }) : _secondary = false;

  /// Pesquisa ou filtro sem resultados: o botão é "Limpar filtros".
  const EmptyState.noResults({
    super.key,
    this.icon = Icons.search_off_rounded,
    this.title = 'Sem resultados',
    required this.message,
    VoidCallback? onClear,
  }) : actionLabel = onClear == null ? null : 'Limpar filtros',
       onAction = onClear,
       actionIcon = Icons.filter_alt_off_outlined,
       _secondary = true;

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData actionIcon;
  final bool _secondary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: JolajuSpacing.x6,
          vertical: JolajuSpacing.x12,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: tokens.surfaceSunken,
                  borderRadius: JolajuRadius.allLg,
                ),
                child: Icon(icon, size: 28, color: tokens.textMuted),
              ),
              const SizedBox(height: JolajuSpacing.x4),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: tokens.textStrong,
                ),
              ),
              const SizedBox(height: JolajuSpacing.x2),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: tokens.textMuted,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: JolajuSpacing.x5),
                if (_secondary)
                  OutlinedButton.icon(
                    onPressed: onAction,
                    icon: Icon(actionIcon, size: 18),
                    label: Text(actionLabel!),
                  )
                else
                  FilledButton.icon(
                    onPressed: onAction,
                    icon: Icon(actionIcon, size: 18),
                    label: Text(actionLabel!),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
