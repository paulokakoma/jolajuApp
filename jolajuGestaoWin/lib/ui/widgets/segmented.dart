import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';
import 'motion.dart';

/// Uma opção de [Segmented]: rótulo e contagem opcional ("Por efetuar 14").
class SegmentOption<T> {
  const SegmentOption(this.value, this.label, {this.count});

  final T value;
  final String label;
  final int? count;
}

/// Pílulas de 2 a 5 opções mutuamente exclusivas, com um indicador que
/// desliza entre elas em `motion-normal` (salta com "reduzir movimento").
class Segmented<T> extends StatefulWidget {
  const Segmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.semanticsLabel,
  }) : assert(options.length >= 2 && options.length <= 5);

  final List<SegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final String? semanticsLabel;

  @override
  State<Segmented<T>> createState() => _SegmentedState<T>();
}

class _SegmentedState<T> extends State<Segmented<T>> {
  late List<GlobalKey> _keys;
  final _stackKey = GlobalKey();
  Rect? _thumb;

  @override
  void initState() {
    super.initState();
    _keys = List.generate(widget.options.length, (_) => GlobalKey());
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void didUpdateWidget(covariant Segmented<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.options.length != widget.options.length) {
      _keys = List.generate(widget.options.length, (_) => GlobalKey());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    if (!mounted) return;
    final index = widget.options.indexWhere((o) => o.value == widget.selected);
    if (index < 0) {
      if (_thumb != null) setState(() => _thumb = null);
      return;
    }
    final box = _keys[index].currentContext?.findRenderObject() as RenderBox?;
    final stack = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || stack == null || !box.hasSize) return;
    final offset = box.localToGlobal(Offset.zero, ancestor: stack);
    final rect = offset & box.size;
    if (rect != _thumb) setState(() => _thumb = rect);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final scheme = theme.colorScheme;
    final thumb = _thumb;

    return Semantics(
      container: true,
      label: widget.semanticsLabel,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: tokens.surfaceSunken,
          borderRadius: JolajuRadius.allPill,
        ),
        child: Stack(
          key: _stackKey,
          children: [
            if (thumb != null)
              AnimatedPositioned(
                duration: JolajuMotion.of(context, JolajuMotion.normal),
                curve: JolajuMotion.standard,
                left: thumb.left,
                top: thumb.top,
                width: thumb.width,
                height: thumb.height,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.surface,
                    borderRadius: JolajuRadius.allPill,
                    boxShadow: JolajuShadows.level1,
                  ),
                ),
              ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < widget.options.length; i++)
                  _SegmentButton(
                    key: _keys[i],
                    option: widget.options[i],
                    selected: widget.options[i].value == widget.selected,
                    onTap: () => widget.onChanged(widget.options[i].value),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SegmentButton<T> extends StatelessWidget {
  const _SegmentButton({
    super.key,
    required this.option,
    required this.selected,
    required this.onTap,
  });

  final SegmentOption<T> option;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final color = selected ? tokens.textStrong : tokens.textMuted;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: JolajuRadius.allPill,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: JolajuSpacing.x3,
            vertical: 6,
          ),
          child: Text.rich(
            TextSpan(
              text: option.label,
              children: [
                if (option.count != null)
                  TextSpan(
                    text: '  ${option.count}',
                    style: TextStyle(
                      color: tokens.textMuted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
            style: theme.textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
