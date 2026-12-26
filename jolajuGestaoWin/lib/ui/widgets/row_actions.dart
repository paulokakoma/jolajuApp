import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';

/// Ações de uma linha de tabela: ícone de lápis (editar) e de caixote do lixo
/// (apagar), com dica ao passar o rato. Igual em todas as tabelas.
class RowActions extends StatelessWidget {
  const RowActions({
    super.key,
    this.onEdit,
    this.onDelete,
    this.leading = const [],
  });

  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  /// Ações próprias da linha, mostradas antes do lápis (ícones).
  final List<Widget> leading;

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ...leading,
        if (onEdit != null)
          IconButton(
            tooltip: 'Editar',
            color: tokens.textMuted,
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined),
          ),
        if (onDelete != null)
          IconButton(
            tooltip: 'Apagar',
            color: JolajuColors.danger,
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
      ],
    );
  }
}

/// Ícone de ação extra numa linha (mesmo aspeto do lápis).
class RowIconAction extends StatelessWidget {
  const RowIconAction({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    color: JolajuTokens.of(context).textMuted,
    onPressed: onPressed,
    icon: Icon(icon),
  );
}
