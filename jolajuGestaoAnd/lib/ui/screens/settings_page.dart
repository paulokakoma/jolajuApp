import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../core/api/api_error.dart';
import '../../core/auth/session_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../data/remote/gestao_api.dart';
import '../forms.dart';
import '../widgets/common.dart';

/// Categorias financeiras (entradas e saídas), editáveis sem rede.
class CategoriesPage extends StatefulWidget {
  const CategoriesPage({super.key});

  @override
  State<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends State<CategoriesPage> {
  List<Json>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await context.read<AppServices>().api.categories();
    if (mounted) setState(() => _items = list);
  }

  Future<void> _edit({Json? category, String type = 'SAIDA'}) async {
    final services = context.read<AppServices>();
    final name = TextEditingController(text: category?.str('name'));
    var kind = category?.str('type', type) ?? type;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(category == null ? 'Nova categoria' : 'Editar categoria'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                maxLength: 60,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Nome'),
              ),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'ENTRADA', label: Text('Entrada')),
                  ButtonSegment(value: 'SAIDA', label: Text('Saída')),
                ],
                selected: {kind},
                onSelectionChanged: (v) => setState(() => kind = v.first),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
    final text = name.text.trim();
    if (ok != true || text.isEmpty || !mounted) return;
    try {
      await services.api.saveCategory(category?.str('id'), text, kind);
      await _load();
      if (mounted) notify(context, 'Categoria $text guardada.');
    } on ApiException catch (e) {
      if (mounted) notify(context, e.message, error: true);
    }
  }

  Future<void> _delete(Json category) async {
    final name = category.str('name');
    final ok = await confirmDelete(
      context,
      'Apagar a categoria $name?',
      'Deixa de aparecer nas listas. Os movimentos já registados com ela '
          'ficam como estão.',
    );
    if (!ok || !mounted) return;
    final api = context.read<AppServices>().api;
    final done = await runAndNotify(
      context,
      () => api.deleteCategory(category.str('id')),
      'Categoria $name apagada.',
    );
    if (done) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator());

    Widget section(String title, String type, Color color) {
      final list =
          items
              .where((c) => c.str('type') == type && c['active'] != false)
              .toList()
            ..sort((a, b) => a.str('name').compareTo(b.str('name')));
      return Panel(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              title: Text(
                title,
                style: TextStyle(fontWeight: FontWeight.w800, color: color),
              ),
              trailing: TextButton.icon(
                onPressed: () => _edit(type: type),
                icon: const Icon(Icons.add),
                label: const Text('Nova'),
              ),
            ),
            const Divider(height: 1),
            if (list.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Sem categorias.',
                  style: TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            for (final c in list)
              ListTile(
                title: Text(c.str('name')),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.edit_outlined, size: 20),
                    IconButton(
                      tooltip: 'Apagar categoria',
                      onPressed: () => _delete(c),
                      icon: const Icon(
                        Icons.delete_outline,
                        color: AppTheme.danger,
                      ),
                    ),
                  ],
                ),
                onTap: () => _edit(category: c),
              ),
          ],
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        section('Entradas', 'ENTRADA', AppTheme.success),
        const SizedBox(height: 12),
        section('Saídas', 'SAIDA', AppTheme.danger),
      ],
    );
  }
}

/// Mudar a palavra-passe do gestor (no servidor; precisa de ligação).
Future<void> changeManagerPassword(BuildContext context) async {
  final current = TextEditingController();
  final next = TextEditingController();
  final again = TextEditingController();
  String? error;
  var busy = false;
  final services = context.read<AppServices>();
  final session = context.read<SessionController>();

  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        Future<void> submit() async {
          if (next.text.length < 6) {
            setState(
              () => error =
                  'A nova palavra-passe tem de ter 6 ou mais caracteres.',
            );
            return;
          }
          if (next.text != again.text) {
            setState(() => error = 'As palavras-passe novas não coincidem.');
            return;
          }
          setState(() {
            busy = true;
            error = null;
          });
          try {
            await services.api.changeMyPassword(current.text, next.text);
            await session.passwordChanged(next.text);
            if (context.mounted) {
              Navigator.pop(context);
              notify(context, 'Palavra-passe mudada.');
            }
          } on ApiException catch (e) {
            setState(() {
              busy = false;
              error = e.isNetworkError
                  ? 'Sem ligação. Esta alteração é feita no servidor.'
                  : e.code == 'WRONG_PASSWORD'
                  ? 'A palavra-passe atual está incorreta.'
                  : e.message;
            });
          }
        }

        return AlertDialog(
          title: const Text('Mudar palavra-passe'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: current,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Palavra-passe atual',
                ),
              ),
              TextField(
                controller: next,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Nova palavra-passe',
                ),
              ),
              TextField(
                controller: again,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Repetir a nova'),
              ),
              if (error != null) ...[
                const SizedBox(height: 12),
                Text(error!, style: const TextStyle(color: AppTheme.danger)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: busy ? null : submit,
              child: Text(busy ? 'A mudar…' : 'Mudar'),
            ),
          ],
        );
      },
    ),
  );
}
