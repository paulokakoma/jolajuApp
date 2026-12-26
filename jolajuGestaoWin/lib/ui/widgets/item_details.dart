import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';
import '../screens/detail_parts.dart';
import 'section_card.dart';

/// Uma ação da página de detalhes. Sem [onPressed] fica desativada (visível,
/// mas sem efeito), nunca desaparece.
class ItemAction {
  const ItemAction({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.primary = false,
    this.destructive = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool primary;
  final bool destructive;
}

/// Página de detalhes de um elemento de uma tabela: voltar, título, estado,
/// todas as ações no topo e os dados por baixo.
class ItemDetails extends StatelessWidget {
  const ItemDetails({
    super.key,
    required this.backLabel,
    required this.onBack,
    required this.title,
    required this.subtitle,
    required this.actions,
    required this.fields,
    this.status,
    this.stats = const [],
    this.below,
    this.inline = false,
  });

  /// Dentro de outro ecrã com scroll (por exemplo, nas Configurações).
  final bool inline;

  final String backLabel;
  final VoidCallback onBack;
  final String title;
  final String subtitle;
  final Widget? status;
  final List<ItemAction> actions;

  /// Números em destaque (opcional).
  final List<DetailStat> stats;

  /// Dados do elemento: rótulo e valor.
  final List<(String, String)> fields;

  /// Conteúdo extra no fim (por exemplo, uma lista ligada ao elemento).
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailHeader(
          backLabel: backLabel,
          onBack: onBack,
          title: title,
          subtitle: subtitle,
          status: status,
          actions: [for (final a in actions) itemActionButton(a)],
        ),
        if (stats.isNotEmpty) ...[
          const SizedBox(height: JolajuSpacing.x6),
          DetailStats(children: stats),
        ],
        if (fields.isNotEmpty) ...[
          const SizedBox(height: JolajuSpacing.x6),
          SectionCard(
            title: 'Dados',
            child: LayoutBuilder(
              builder: (context, box) {
                final columns = box.maxWidth >= 720 ? 2 : 1;
                final width =
                    (box.maxWidth - JolajuSpacing.x6 * (columns - 1)) / columns;
                return Wrap(
                  spacing: JolajuSpacing.x6,
                  runSpacing: JolajuSpacing.x4,
                  children: [
                    for (final (label, value) in fields)
                      SizedBox(
                        width: width,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label.toUpperCase(),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: tokens.textMuted,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                              ),
                            ),
                            const SizedBox(height: JolajuSpacing.x1),
                            Text(
                              value.isEmpty ? '—' : value,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: tokens.textStrong,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
        if (below != null) ...[
          const SizedBox(height: JolajuSpacing.x6),
          below!,
        ],
      ],
    );
    if (inline) return content;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(JolajuSpacing.x8),
      child: content,
    );
  }
}

/// Botão de uma [ItemAction] (desativado quando não há [ItemAction.onPressed]).
Widget itemActionButton(ItemAction a) {
  final icon = Icon(a.icon, size: 18);
  final label = Text(a.label);
  if (a.primary) {
    return FilledButton.icon(onPressed: a.onPressed, icon: icon, label: label);
  }
  return OutlinedButton.icon(
    onPressed: a.onPressed,
    style: a.destructive
        ? OutlinedButton.styleFrom(foregroundColor: JolajuColors.danger)
        : null,
    icon: icon,
    label: label,
  );
}

/// Linha de tabela que abre os detalhes ao clicar (sem caixa de seleção).
DataRow detailsRow({
  required List<DataCell> cells,
  required VoidCallback onOpen,
}) => DataRow(
  cells: cells,
  onSelectChanged: (_) => onOpen(),
  mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
);
