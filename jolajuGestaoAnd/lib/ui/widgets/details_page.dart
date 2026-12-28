import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import 'common.dart';

/// Ação de um elemento. Sem [onPressed] fica visível mas inativa (nunca
/// desaparece). [onPressed] devolve `true` quando a página deve fechar.
class DetailAction {
  const DetailAction(
    this.label,
    this.icon, {
    this.onPressed,
    this.primary = false,
    this.destructive = false,
  });

  final String label;
  final IconData icon;
  final Future<bool> Function()? onPressed;
  final bool primary;
  final bool destructive;
}

/// Abre os detalhes de um elemento, com todas as ações dele.
Future<void> openDetails(
  BuildContext context, {
  required String title,
  String? subtitle,
  (String, Tone, IconData)? status,
  required List<(String, String)> fields,
  List<DetailAction> actions = const [],
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (context) => _DetailsPage(
      title: title,
      subtitle: subtitle,
      status: status,
      fields: fields,
      actions: actions,
    ),
  ),
);

class _DetailsPage extends StatelessWidget {
  const _DetailsPage({
    required this.title,
    required this.subtitle,
    required this.status,
    required this.fields,
    required this.actions,
  });

  final String title;
  final String? subtitle;
  final (String, Tone, IconData)? status;
  final List<(String, String)> fields;
  final List<DetailAction> actions;

  @override
  Widget build(BuildContext context) {
    Widget button(DetailAction a) {
      final run = a.onPressed == null
          ? null
          : () async {
              final close = await a.onPressed!();
              if (close && context.mounted) Navigator.of(context).pop();
            };
      final child = Text(a.label);
      final icon = Icon(a.icon, size: 18);
      if (a.primary) {
        return FilledButton.icon(onPressed: run, icon: icon, label: child);
      }
      return OutlinedButton.icon(
        onPressed: run,
        icon: icon,
        label: child,
        style: a.destructive
            ? OutlinedButton.styleFrom(foregroundColor: AppTheme.danger)
            : null,
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(title, overflow: TextOverflow.ellipsis)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (subtitle != null || status != null)
            Row(
              children: [
                if (subtitle != null)
                  Expanded(
                    child: Text(
                      subtitle!,
                      style: const TextStyle(color: AppTheme.textSecondary),
                    ),
                  )
                else
                  const Spacer(),
                if (status != null)
                  StatusPill(status!.$1, tone: status!.$2, icon: status!.$3),
              ],
            ),
          const SizedBox(height: 12),
          if (actions.isNotEmpty) ...[
            for (final a in actions)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SizedBox(width: double.infinity, child: button(a)),
              ),
            const SizedBox(height: 8),
          ],
          Panel(
            title: 'Dados',
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Column(
              children: [
                for (final (label, value) in fields)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 110,
                          child: Text(
                            label,
                            style: const TextStyle(
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            value.isEmpty ? '—' : value,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
