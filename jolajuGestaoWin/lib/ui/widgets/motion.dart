import 'package:material_ui/material_ui.dart';

/// Tokens de movimento do design system. O movimento confirma o que mudou e
/// nunca decora; com "reduzir movimento" ativo tudo passa a corte instantâneo.
abstract final class JolajuMotion {
  /// Hover e cor.
  static const Duration instant = Duration(milliseconds: 100);

  /// Chips, tooltip e checkbox.
  static const Duration fast = Duration(milliseconds: 160);

  /// Segmentos, barra lateral e expansões.
  static const Duration normal = Duration(milliseconds: 240);

  /// Barras de progresso e troca do esqueleto para o conteúdo.
  static const Duration emphasis = Duration(milliseconds: 400);

  /// Números que contam de 0 até ao valor.
  static const Duration count = Duration(milliseconds: 800);

  static const Curve easeOut = Curves.easeOutCubic;
  static const Curve standard = Curves.easeInOutCubic;

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// [value], ou zero com "reduzir movimento".
  static Duration of(BuildContext context, Duration value) =>
      reduced(context) ? Duration.zero : value;
}

/// Número que conta de 0 até [value] ao entrar (e de novo quando muda), com
/// algarismos tabulares para não saltar.
class CountUp extends StatelessWidget {
  const CountUp({
    super.key,
    required this.value,
    required this.format,
    this.style,
  });

  final double value;
  final String Function(double value) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final tabular = (style ?? const TextStyle()).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Semantics(
      label: format(value),
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value),
        duration: JolajuMotion.of(context, JolajuMotion.count),
        curve: JolajuMotion.easeOut,
        builder: (context, v, _) => Text(format(v), style: tabular),
      ),
    );
  }
}

/// Entrada com fade e 4 px de subida em `motion-emphasis`. [delay] escalona
/// blocos vizinhos sem ultrapassar 240 ms.
class FadeRise extends StatelessWidget {
  const FadeRise({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  @override
  Widget build(BuildContext context) {
    final reduced = JolajuMotion.reduced(context);
    if (reduced) return child;
    final lead = (index * 60).clamp(0, 240);
    final total = JolajuMotion.emphasis.inMilliseconds + lead;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(lead / total, 1, curve: JolajuMotion.easeOut),
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 4 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Barra de progresso que cresce a partir da esquerda em `motion-emphasis`.
class GrowBar extends StatelessWidget {
  const GrowBar({
    super.key,
    required this.value,
    required this.color,
    required this.track,
    this.height = 6,
    this.semanticsLabel,
  });

  /// Entre 0 e 1.
  final double value;
  final Color color;
  final Color track;
  final double height;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final clamped = value.isFinite ? value.clamp(0.0, 1.0) : 0.0;
    return Semantics(
      label: semanticsLabel,
      value: '${(clamped * 100).round()}%',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: SizedBox(
          height: height,
          child: DecoratedBox(
            decoration: BoxDecoration(color: track),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: clamped),
              duration: JolajuMotion.of(context, JolajuMotion.emphasis),
              curve: JolajuMotion.easeOut,
              builder: (context, v, _) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: v,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(height),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
