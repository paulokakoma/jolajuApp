import 'package:material_ui/material_ui.dart';

/// Contentor de tabelas (`DataTable`): ocupa toda a largura disponível e,
/// quando as colunas não cabem, faz scroll horizontal em vez de as cortar.
/// O scroll vertical continua a funcionar como antes.
class TableScroll extends StatelessWidget {
  const TableScroll({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
