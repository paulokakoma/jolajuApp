import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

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
    final theme = Theme.of(context);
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
                  : TableScroll(
                      child: DataTable(
                        columns: const [
                          DataColumn(numeric: true, label: Text('#')),
                          DataColumn(label: Text('EVENTO')),
                          DataColumn(label: Text('AGREGADO')),
                          DataColumn(label: Text('ESTADO')),
                          DataColumn(numeric: true, label: Text('TENTATIVAS')),
                          DataColumn(label: Text('CRIADO EM')),
                          DataColumn(label: Text('DETALHE / ERRO')),
                        ],
                        rows: [
                          for (final e in _entries)
                            DataRow(
                              cells: [
                                DataCell(Text('${e.localSequence}')),
                                DataCell(
                                  Text(
                                    e.eventType,
                                    style: theme.textTheme.labelMedium,
                                  ),
                                ),
                                DataCell(Text(e.aggregateType)),
                                DataCell(
                                  SyncStatusChip(syncStatus: e.status.code),
                                ),
                                DataCell(Text('${e.attempts}')),
                                DataCell(Text(Formats.dateTime(e.createdAt))),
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
        ],
      ),
    );
  }
}
