import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../core/auth/session_controller.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/remote/gestao_api.dart';
import '../../data/sync/outbox_sync.dart';
import '../forms.dart';
import '../labels.dart';
import '../widgets/common.dart';
import 'couriers_page.dart';
import 'plans_page.dart';

class MoreTab extends StatelessWidget {
  const MoreTab({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final sync = context.watch<OutboxSync>();
    final user = session.user;

    void open(String title, Widget body) => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => Scaffold(appBar: AppBar(title: Text(title)), body: body),
          ),
        );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Panel(
          child: Row(
            children: [
              CircleAvatar(radius: 24, child: Text(user?.initials ?? '?')),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user?.fullName ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(user?.roleLabel ?? '', style: const TextStyle(color: AppTheme.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: const Text('Encomendas'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open('Encomendas', const _OrdersView()),
              ),
              ListTile(
                leading: const Icon(Icons.delivery_dining_outlined),
                title: const Text('Entregadores e operadores'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open('Entregadores e operadores', const CouriersPage()),
              ),
              ListTile(
                leading: const Icon(Icons.event_repeat),
                title: const Text('Planos e promoções'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open('Planos e promoções', const PlansPage()),
              ),
              ListTile(
                leading: const Icon(Icons.water_drop_outlined),
                title: const Text('Garrafões'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open('Garrafões', const _BottlesView()),
              ),
              ListTile(
                leading: const Icon(Icons.sync_rounded),
                title: const Text('Sincronização'),
                subtitle: Text(
                  sync.pending == 0
                      ? (sync.lastSyncAt == null
                          ? 'Sem alterações por enviar'
                          : 'Tudo enviado · ${Formatters.time(sync.lastSyncAt)}')
                      : '${sync.pending} alteração(ões) por enviar',
                ),
                trailing: sync.problems > 0
                    ? StatusPill('${sync.problems} recusada(s)', tone: Tone.danger)
                    : null,
                onTap: () => sync.sync(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Panel(
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.logout, color: AppTheme.danger),
            title: const Text('Terminar sessão', style: TextStyle(color: AppTheme.danger)),
            onTap: () async {
              if (sync.pending > 0) {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Há alterações por enviar'),
                    content: Text(
                      '${sync.pending} alteração(ões) ainda não chegaram ao servidor. '
                      'Ficam guardadas e são enviadas no próximo login.',
                    ),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Voltar')),
                      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sair')),
                    ],
                  ),
                );
                if (ok != true) return;
              }
              await session.logout();
            },
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Versão ${AppConfig.appVersion} · ${AppConfig.apiBaseUrl}',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
        ),
      ],
    );
  }
}

class _OrdersView extends StatelessWidget {
  const _OrdersView();

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showFormSheet(context, const NewOrderForm()),
        icon: const Icon(Icons.add),
        label: const Text('Encomenda'),
      ),
      body: AsyncView<List<Json>>(
        load: api.orders,
        builder: (context, list, reload) {
          if (list.isEmpty) {
            return ListView(
              children: const [MessageView(icon: Icons.receipt_long, title: 'Ainda não há encomendas')],
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: list.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final o = list[i];
              final (label, tone) = Labels.order(o.str('status'));
              final items = [
                for (final it in (o['items'] as List? ?? const []))
                  if (it is Map) '${it['quantity']}× ${it['description']}',
              ].join(', ');
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${o.str('code')} · ${Formatters.money(o.amount('totalAmount'))}'),
                subtitle: Text('$items\n${Formatters.dateTime(o.date('createdAt'))}'),
                isThreeLine: true,
                trailing: StatusPill(label, tone: tone),
              );
            },
          );
        },
      ),
    );
  }
}

class _BottlesView extends StatelessWidget {
  const _BottlesView();

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    return AsyncView<List<Json>>(
      load: api.bottleBalances,
      builder: (context, rows, reload) {
        final totals = <String, Map<String, int>>{};
        for (final r in rows) {
          final holder = r.str('holderType');
          final state = r.str('physicalState');
          final map = totals.putIfAbsent(holder, () => {});
          map[state] = (map[state] ?? 0) + (r['quantity'] as num? ?? 0).toInt();
        }
        const holders = {'ARMAZEM': 'Armazém', 'ENTREGADOR': 'Com entregadores', 'CLIENTE': 'Em clientes'};
        if (totals.isEmpty) {
          return ListView(
            children: const [
              MessageView(icon: Icons.water_drop_outlined, title: 'Sem garrafões registados'),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final h in holders.entries)
              if (totals[h.key] != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Panel(
                    title: h.value,
                    child: Wrap(
                      spacing: 20,
                      runSpacing: 8,
                      children: [
                        for (final s in const {'CHEIO': 'Cheios', 'VAZIO': 'Vazios', 'DANIFICADO': 'Danificados'}.entries)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${totals[h.key]![s.key] ?? 0}',
                                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                              Text(s.value, style: const TextStyle(color: AppTheme.textSecondary)),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
          ],
        );
      },
    );
  }
}
