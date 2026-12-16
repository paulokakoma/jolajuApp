import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../core/theme/app_theme.dart';
import '../../data/remote/gestao_api.dart';
import '../forms.dart';
import 'client_page.dart';
import '../labels.dart';
import '../widgets/common.dart';

class ClientsTab extends StatefulWidget {
  const ClientsTab({super.key});

  @override
  State<ClientsTab> createState() => _ClientsTabState();
}

class _ClientsTabState extends State<ClientsTab> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showFormSheet(context, const NewClientForm()),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Cliente'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              key: const Key('client-search'),
              decoration: const InputDecoration(
                hintText: 'Procurar por nome, telefone ou código',
                prefixIcon: Icon(Icons.search),
              ),
              onSubmitted: (v) => setState(() => _query = v.trim()),
              onChanged: (v) {
                if (v.isEmpty) setState(() => _query = '');
              },
            ),
          ),
          Expanded(
            child: AsyncView<List<Json>>(
              key: ValueKey(_query),
              load: () => api.clients(query: _query),
              builder: (context, list, reload) {
                if (list.isEmpty) {
                  return ListView(
                    children: const [
                      MessageView(
                        icon: Icons.person_search,
                        title: 'Nenhum cliente encontrado',
                      ),
                    ],
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final c = list[i];
                    final (label, tone) = Labels.client(c.str('status'));
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: AppTheme.softBlue,
                        child: Text(c.str('name', '?')[0].toUpperCase()),
                      ),
                      title: Text(c.str('name')),
                      subtitle: Text(
                        '${c.str('phone')} · Quadra ${c.str('block')}',
                      ),
                      trailing: StatusPill(label, tone: tone),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ClientPage(client: c),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
