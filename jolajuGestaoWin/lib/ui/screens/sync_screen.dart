import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../widgets/pager.dart';
import '../widgets/sync_actions.dart';
import '../../app/app_dependencies.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/outbox_entry.dart';
import '../../data/sync/sync_service.dart';
import '../widgets/empty_state.dart';
import '../widgets/kpi_card.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';
import '../widgets/table_scroll.dart';
import '../widgets/status_chip.dart';

class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key, required this.onDataChanged});

  final VoidCallback onDataChanged;

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  int _page = 0;
  List<OutboxEntry> _entries = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // O ecrã pode ter sido recriado (dados alterados) antes de carregar.
    if (!mounted) return;
    setState(() => _loading = true);
    final entries = await context.read<AppDependencies>().outbox.all();
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _loading = false;
    });
  }

  Future<void> _syncNow() async {
    await syncWithLogin(context);
    await _load();
    widget.onDataChanged();
  }

  Future<void> _testConnection() async {
    final sync = context.read<SyncController>();
    final ok = await sync.testConnection();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Ligação ao servidor confirmada.'
              : 'Não foi possível contactar o servidor.',
        ),
      ),
    );
  }

  Future<void> _retryFailed() async {
    final deps = context.read<AppDependencies>();
    final count = await deps.outbox.retryFailed();
    await deps.sync.refreshCounts();
    await _load();
    widget.onDataChanged();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$count evento(s) repostos na fila de sincronização.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    final sync = context.watch<SyncController>();
    final deps = context.read<AppDependencies>();

    return Padding(
      padding: const EdgeInsets.all(JolajuSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: KpiCard(
                  title: 'Por sincronizar',
                  value: '${sync.pendingCount}',
                  icon: Icons.cloud_upload_outlined,
                  accentColor: tokens.warning,
                  containerColor: tokens.warningContainer,
                ),
              ),
              const SizedBox(width: JolajuSpacing.x4),
              Expanded(
                child: KpiCard(
                  title: 'Com atenção / conflitos',
                  value: '${sync.attentionCount}',
                  icon: Icons.sync_problem_outlined,
                  accentColor: sync.attentionCount > 0
                      ? tokens.danger
                      : tokens.neutral,
                  containerColor: sync.attentionCount > 0
                      ? tokens.dangerContainer
                      : tokens.neutralContainer,
                ),
              ),
              const SizedBox(width: JolajuSpacing.x4),
              Expanded(
                child: KpiCard(
                  title: 'Estado do servidor',
                  value: sync.serverReachable == true
                      ? 'Ligado'
                      : sync.serverReachable == false
                      ? 'Sem ligação'
                      : 'Por testar',
                  subtitle: deps.api.baseUrl,
                  icon: sync.serverReachable == false
                      ? Icons.cloud_off_outlined
                      : Icons.cloud_done_outlined,
                ),
              ),
              const SizedBox(width: JolajuSpacing.x4),
              Expanded(
                child: KpiCard(
                  title: 'Última sincronização',
                  value: sync.lastSyncedAt == null
                      ? '—'
                      : Formats.time(sync.lastSyncedAt),
                  subtitle: sync.lastMessage ?? sync.lastError,
                  icon: Icons.history,
                ),
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x5),

          Wrap(
            alignment: WrapAlignment.end,
            spacing: JolajuSpacing.x3,
            runSpacing: JolajuSpacing.x2,
            children: [
              OutlinedButton.icon(
                onPressed: _testConnection,
                icon: const Icon(Icons.network_check_outlined, size: 18),
                label: const Text('Testar ligação'),
              ),
              if (sync.attentionCount > 0)
                OutlinedButton.icon(
                  onPressed: _retryFailed,
                  icon: const Icon(Icons.replay_outlined, size: 18),
                  label: const Text('Reenviar falhados'),
                ),
              FilledButton.icon(
                onPressed: sync.syncing ? null : _syncNow,
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: Text(
                  sync.syncing ? 'A sincronizar...' : 'Sincronizar agora',
                ),
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x4),

          Expanded(
            child: SectionCard(
              title: 'Fila local de operações (Outbox)',
              subtitle:
                  '${_entries.length} evento(s) registados neste dispositivo',
              padding: EdgeInsets.zero,
              child: _loading
                  ? const TableSkeleton(columns: 5)
                  : _entries.isEmpty
                  ? const EmptyState(
                      icon: Icons.check_circle_outline,
                      title: 'Fila vazia',
                      message: 'As operações offline aparecem aqui com o estado de sincronização.',
                    )
                  : PagedTable(
                      total: _entries.length,
                      page: _page,
                      onPage: (p) => setState(() => _page = p),
                      table: TableScroll(
                        child: DataTable(
                          columns: const [
                            DataColumn(label: Text('O QUE FOI FEITO')),
                            DataColumn(label: Text('QUANDO')),
                            DataColumn(label: Text('ESTADO')),
                            DataColumn(label: Text('MOTIVO')),
                          ],
                          rows: [
                            for (final e in pageOf(_entries, _page))
                              DataRow(
                                cells: [
                                  DataCell(Text(syncEventLabel(e.eventType))),
                                  DataCell(Text(Formats.dateTime(e.createdAt))),
                                  DataCell(
                                    SyncStatusChip(syncStatus: e.status.code),
                                  ),
                                  DataCell(
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        maxWidth: 280,
                                      ),
                                      child: Text(
                                        e.lastError ?? '—',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nome do registo da fila em português simples (em vez do código interno).
String syncEventLabel(String code) {
  const known = {
    'CLIENT_CREATED': 'Novo cliente',
    'CLIENT_UPDATED': 'Cliente alterado',
    'CLIENT_DELETED': 'Cliente apagado',
    'CLIENT_STATUS_CHANGED': 'Estado do cliente mudado',
    'ORDER_CREATED': 'Nova encomenda',
    'ORDER_UPDATED': 'Encomenda alterada',
    'ORDER_DELETED': 'Encomenda apagada',
    'ORDER_CANCELLED': 'Encomenda cancelada',
    'ORDER_STATUS_CHANGED': 'Estado da encomenda mudado',
    'DELIVERY_CREATED': 'Nova entrega',
    'DELIVERY_ASSIGNED': 'Entrega dada ao entregador',
    'DELIVERY_STARTED': 'Entrega a caminho',
    'DELIVERY_COMPLETED': 'Entrega feita',
    'DELIVERY_FAILED': 'Entrega falhada',
    'DELIVERY_RESCHEDULED': 'Entrega remarcada',
    'DELIVERY_CANCELLED': 'Entrega cancelada',
    'FINANCE_MOVEMENT_RECORDED': 'Novo movimento',
    'FINANCE_MOVEMENT_UPDATED': 'Movimento alterado',
    'FINANCE_MOVEMENT_DELETED': 'Movimento apagado',
    'FINANCE_CATEGORY_SAVED': 'Categoria guardada',
    'FINANCE_CATEGORY_DELETED': 'Categoria apagada',
    'PAYABLE_CREATED': 'Nova conta a pagar',
    'PAYABLE_UPDATED': 'Conta a pagar alterada',
    'PAYABLE_DELETED': 'Conta a pagar apagada',
    'PAYABLE_PAID': 'Conta paga',
    'PRODUCT_SAVED': 'Produto guardado',
    'PRODUCT_DELETED': 'Produto apagado',
    'BOTTLE_MOVEMENT_RECORDED': 'Movimento de garrafões',
    'BOTTLE_UPDATED': 'Garrafão alterado',
    'BOTTLE_DELETED': 'Garrafão apagado',
    'COURIER_CREATED': 'Nova conta da equipa',
    'COURIER_UPDATED': 'Conta da equipa alterada',
    'COURIER_PASSWORD_RESET': 'Palavra-passe mudada',
    'COURIER_DELETED': 'Conta da equipa apagada',
    'PLAN_SAVED': 'Plano guardado',
    'PLAN_DELETED': 'Plano apagado',
    'PROMOTION_SAVED': 'Promoção guardada',
    'PROMOTION_DELETED': 'Promoção apagada',
    'SUBSCRIPTION_CREATED': 'Nova subscrição',
    'SUBSCRIPTION_ENDED': 'Subscrição terminada',
    'SUBSCRIPTION_EXTRA': 'Entrega extra da subscrição',
    'SMS_QUEUED': 'SMS para enviar',
  };
  return known[code] ?? 'Outro registo';
}
