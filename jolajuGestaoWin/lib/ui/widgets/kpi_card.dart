import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';
import 'motion.dart';

/// Variação de um KPI: valor, sentido e contra o quê ("vs. novembro").
class KpiDelta {
  const KpiDelta({
    required this.label,
    required this.up,
    required this.against,
    this.good,
  });

  /// "12,4%", "46".
  final String label;
  final bool up;

  /// "vs. novembro no mesmo dia".
  final String against;

  /// Se a variação é boa; por omissão, subir é bom.
  final bool? good;
}

/// Cartão de indicador: rótulo, ícone circular, valor grande com unidade e
/// uma linha de contexto (referência, variação ou próxima data).
class KpiCard extends StatefulWidget {
  const KpiCard({
    super.key,
    required this.title,
    required this.icon,
    this.value,
    this.numericValue,
    this.format,
    this.unit,
    this.subtitle,
    this.delta,
    this.progress,
    this.accentColor,
    this.containerColor,
    this.footer,
    this.onTap,
  }) : assert(value != null || (numericValue != null && format != null));

  final String title;
  final IconData icon;

  /// Valor já formatado. Use [numericValue] + [format] para contar de 0.
  final String? value;
  final double? numericValue;
  final String Function(double)? format;

  /// "AOA", "de 52", "garrafões": ao lado do número, em `text-muted`.
  final String? unit;

  /// Linha de contexto. Com [delta], vem depois da variação.
  final String? subtitle;
  final KpiDelta? delta;

  /// Barra de progresso opcional (0 a 1).
  final double? progress;
  final Color? accentColor;
  final Color? containerColor;

  /// Conteúdo opcional por baixo do contexto.
  final Widget? footer;
  final VoidCallback? onTap;

  @override
  State<KpiCard> createState() => _KpiCardState();
}

class _KpiCardState extends State<KpiCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final scheme = theme.colorScheme;
    final fg = widget.accentColor ?? scheme.primary;
    final bg = widget.containerColor ?? scheme.primaryContainer;
    final valueStyle = theme.textTheme.headlineSmall?.copyWith(
      color: tokens.textStrong,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final ctxStyle = theme.textTheme.bodySmall?.copyWith(
      color: tokens.textMuted,
    );

    final delta = widget.delta;
    final good = delta == null ? null : (delta.good ?? delta.up);

    final card = AnimatedContainer(
      duration: JolajuMotion.of(context, JolajuMotion.instant),
      padding: const EdgeInsets.all(JolajuSpacing.x5),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: JolajuRadius.allLg,
        // Borda em repouso; sombra só em hover (nunca as duas em repouso).
        border: Border.all(color: tokens.borderSubtle),
        boxShadow: _hover && widget.onTap != null ? JolajuShadows.level1 : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.title,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                child: Icon(widget.icon, size: 20, color: fg),
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x2),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 6,
            children: [
              if (widget.numericValue != null && widget.format != null)
                CountUp(
                  value: widget.numericValue!,
                  format: widget.format!,
                  style: valueStyle,
                )
              else
                Text(widget.value ?? '', style: valueStyle),
              if (widget.unit != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    widget.unit!,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: tokens.textMuted,
                    ),
                  ),
                ),
            ],
          ),
          if (widget.progress != null) ...[
            const SizedBox(height: JolajuSpacing.x3),
            GrowBar(
              value: widget.progress!,
              color: fg,
              track: tokens.surfaceSunken,
              semanticsLabel: widget.title,
            ),
          ],
          if (delta != null ||
              (widget.subtitle != null && widget.subtitle!.isNotEmpty)) ...[
            const SizedBox(height: JolajuSpacing.x2),
            Text.rich(
              TextSpan(
                children: [
                  if (delta != null) ...[
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Icon(
                        delta.up
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        size: 14,
                        color: good! ? tokens.success : tokens.danger,
                      ),
                    ),
                    TextSpan(
                      text: '${delta.label} ',
                      style: TextStyle(
                        color: good ? tokens.success : tokens.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextSpan(text: delta.against),
                    if (widget.subtitle != null) const TextSpan(text: ' · '),
                  ],
                  if (widget.subtitle != null) TextSpan(text: widget.subtitle),
                ],
              ),
              style: ctxStyle?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          if (widget.footer != null) ...[
            const SizedBox(height: JolajuSpacing.x3),
            widget.footer!,
          ],
        ],
      ),
    );

    if (widget.onTap == null) return card;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: JolajuRadius.allLg,
          child: card,
        ),
      ),
    );
  }
}
