import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';

/// Brilho que percorre os blocos de [SkeletonBox] enquanto os dados
/// carregam. Com "reduzir movimento" os blocos ficam parados.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, required this.child});

  final Widget child;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'A carregar',
      child: ExcludeSemantics(
        child: _Shimmer(animation: _controller, child: widget.child),
      ),
    );
  }
}

class _Shimmer extends InheritedWidget {
  const _Shimmer({required this.animation, required super.child});

  final Animation<double> animation;

  @override
  bool updateShouldNotify(_Shimmer oldWidget) =>
      animation != oldWidget.animation;
}

/// Bloco do esqueleto, com o tamanho do texto ou valor que substitui.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 14,
    this.radius = JolajuRadius.sm,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    final base = tokens.surfaceSunken;
    final light = tokens.surfaceContainerHigh;
    final animation = context
        .dependOnInheritedWidgetOfExactType<_Shimmer>()
        ?.animation;
    final shape = BorderRadius.circular(radius);

    Widget box(Decoration decoration) => SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(decoration: decoration),
    );

    if (animation == null) {
      return box(BoxDecoration(color: base, borderRadius: shape));
    }
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = animation.value;
        return box(
          BoxDecoration(
            borderRadius: shape,
            gradient: LinearGradient(
              begin: Alignment(-2 + 3 * t, 0),
              end: Alignment(-1 + 3 * t, 0),
              colors: [base, light, base],
            ),
          ),
        );
      },
    );
  }
}

/// Esqueleto de uma tabela ou lista: [rows] linhas com [columns] colunas.
class TableSkeleton extends StatelessWidget {
  const TableSkeleton({super.key, this.rows = 8, this.columns = 5});

  final int rows;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final divider = JolajuTokens.of(context).borderSubtle;
    // Larguras variadas para não parecer uma grelha uniforme.
    const widths = [0.55, 0.9, 0.7, 0.45, 0.8, 0.6];
    return Skeleton(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          children: [
            for (var r = 0; r < rows; r++) ...[
              if (r > 0) Divider(height: 1, color: divider),
              SizedBox(
                height: JolajuSizes.tableRow,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: JolajuSpacing.x4,
                  ),
                  child: Row(
                    children: [
                      for (var c = 0; c < columns; c++) ...[
                        if (c > 0) const SizedBox(width: JolajuSpacing.x6),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: widths[(r + c) % widths.length],
                              child: const SkeletonBox(height: 12),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Esqueleto de uma fila de cartões de indicadores.
class KpiRowSkeleton extends StatelessWidget {
  const KpiRowSkeleton({super.key, this.count = 4});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return Skeleton(
      child: Row(
        children: [
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(width: JolajuSpacing.x5),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(JolajuSpacing.x5),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: JolajuRadius.allLg,
                  border: Border.all(color: tokens.borderSubtle),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 120, height: 12),
                    SizedBox(height: JolajuSpacing.x3),
                    SkeletonBox(width: 90, height: 26),
                    SizedBox(height: JolajuSpacing.x2),
                    SkeletonBox(width: 150, height: 10),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
