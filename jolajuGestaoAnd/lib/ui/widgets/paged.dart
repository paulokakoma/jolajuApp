import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Linhas por página em todas as listas.
const kPageSize = 10;

/// Lista com páginas de [kPageSize]: nunca uma lista infinita.
/// [header] fica por cima (botões, totais, filtros).
class PagedList<T> extends StatefulWidget {
  const PagedList({
    super.key,
    required this.items,
    required this.itemBuilder,
    this.header = const [],
    this.padding = const EdgeInsets.fromLTRB(16, 12, 16, 96),
    this.divided = false,
  });

  final List<T> items;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final List<Widget> header;
  final EdgeInsets padding;

  /// Linha fina entre itens (listas de ListTile); sem ela, espaço de 10.
  final bool divided;

  @override
  State<PagedList<T>> createState() => _PagedListState<T>();
}

class _PagedListState<T> extends State<PagedList<T>> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final total = widget.items.length;
    final pages = (total / kPageSize).ceil();
    if (_page >= pages) _page = pages == 0 ? 0 : pages - 1;
    final from = _page * kPageSize;
    final shown = widget.items.skip(from).take(kPageSize).toList();
    return ListView(
      padding: widget.padding,
      children: [
        ...widget.header,
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0)
            widget.divided
                ? const Divider(height: 1)
                : const SizedBox(height: 10),
          widget.itemBuilder(context, shown[i]),
        ],
        if (total > kPageSize)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Anterior',
                  onPressed: _page > 0 ? () => setState(() => _page--) : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text(
                  '${from + 1}–${from + shown.length} de $total',
                  style: const TextStyle(color: AppTheme.textSecondary),
                ),
                IconButton(
                  tooltip: 'Seguinte',
                  onPressed: _page + 1 < pages
                      ? () => setState(() => _page++)
                      : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
