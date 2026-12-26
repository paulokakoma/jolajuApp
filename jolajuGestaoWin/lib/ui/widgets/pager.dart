import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';

/// Linhas por página em todas as tabelas.
const int kPageSize = 10;

/// Página [page] (a contar de 0) de [all]; uma página fora do fim mostra a
/// última.
List<T> pageOf<T>(List<T> all, int page) {
  if (all.length <= kPageSize) return all;
  final last = (all.length - 1) ~/ kPageSize;
  final p = page.clamp(0, last);
  final start = p * kPageSize;
  return all.sublist(start, (start + kPageSize).clamp(0, all.length));
}

/// Barra por baixo da tabela: "11–20 de 34" e setas. Só aparece com mais de
/// [kPageSize] linhas.
class Pager extends StatelessWidget {
  const Pager({
    super.key,
    required this.total,
    required this.page,
    required this.onPage,
  });

  final int total;
  final int page;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    if (total <= kPageSize) return const SizedBox.shrink();
    final tokens = JolajuTokens.of(context);
    final last = (total - 1) ~/ kPageSize;
    final p = page.clamp(0, last);
    final from = p * kPageSize + 1;
    final to = ((p + 1) * kPageSize).clamp(0, total);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: JolajuSpacing.x4,
        vertical: JolajuSpacing.x2,
      ),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: tokens.borderSubtle)),
      ),
      child: Row(
        children: [
          const Spacer(),
          Text(
            '$from–$to de $total',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: tokens.textMuted),
          ),
          const SizedBox(width: JolajuSpacing.x3),
          IconButton(
            tooltip: 'Página anterior',
            onPressed: p > 0 ? () => onPage(p - 1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Text('${p + 1} / ${last + 1}'),
          IconButton(
            tooltip: 'Página seguinte',
            onPressed: p < last ? () => onPage(p + 1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

/// Tabela com a barra de páginas por baixo (a tabela ocupa o espaço livre).
class PagedTable extends StatelessWidget {
  const PagedTable({
    super.key,
    required this.table,
    required this.total,
    required this.page,
    required this.onPage,
  });

  final Widget table;
  final int total;
  final int page;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Column(
      mainAxisSize: box.hasBoundedHeight ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (box.hasBoundedHeight) Expanded(child: table) else table,
        Pager(total: total, page: page, onPage: onPage),
      ],
    ),
  );
}
