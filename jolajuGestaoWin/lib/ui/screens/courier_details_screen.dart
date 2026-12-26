import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/managed_user.dart';
import '../../data/repositories/details_repository.dart';
import '../widgets/section_card.dart';
import '../widgets/status_chip.dart';
import 'detail_parts.dart';

/// Página de detalhes de um entregador: o dia, o mês, os garrafões que tem
/// consigo e as últimas entregas.
class CourierDetailsScreen extends StatefulWidget {
  const CourierDetailsScreen({
    super.key,
    required this.courier,
    required this.onBack,
    this.actions = const [],
  });

  final ManagedUser courier;
  final VoidCallback onBack;

  /// Ações da conta (editar, palavra-passe, desativar, apagar).
  final List<Widget> actions;

  @override
  State<CourierDetailsScreen> createState() => _CourierDetailsScreenState();
}

class _CourierDetailsScreenState extends State<CourierDetailsScreen> {
  CourierDetails? _details;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final details = await context.read<AppDependencies>().details.courier(
      courierId: widget.courier.id,
      courierName: widget.courier.fullName,
    );
    if (!mounted) return;
    setState(() => _details = details);
  }

  @override
  Widget build(BuildContext context) {
    final d = _details;
    if (d == null) return const DetailSkeleton();
    final c = widget.courier;
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final rate = d.successRate;
    final month = Formats.month(DateTime.now());

    return SingleChildScrollView(
      padding: const EdgeInsets.all(JolajuSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailHeader(
            backLabel: 'Entregadores',
            onBack: widget.onBack,
            title: c.fullName,
            subtitle: 'Nome de acesso: ${c.username}',
            actions: widget.actions,
            status: StatusChip(
              label: c.active ? 'Ativo' : 'Desativado',
              tone: c.active ? SemanticTone.success : SemanticTone.neutral,
              icon: c.active ? Icons.check_circle_outline : Icons.block,
            ),
          ),
          const SizedBox(height: JolajuSpacing.x6),
          DetailStats(
            children: [
              DetailStat(
                label: 'Hoje',
                value: '${d.todayDone} de ${d.todayAssigned}',
                detail: 'Entregas concluídas de atribuídas',
              ),
              DetailStat(
                label: 'Entregas em $month',
                value: Formats.integer(d.monthDone),
                detail: d.monthFailed == 0
                    ? 'Nenhuma falhada'
                    : '${d.monthFailed} falhada(s)',
              ),
              DetailStat(
                label: 'Taxa de sucesso',
                value: rate == null ? '—' : Formats.percent(rate * 100),
                detail: 'De ${d.monthTotal} entregas no mês',
              ),
              DetailStat(
                label: 'Recebido em $month',
                value: Formats.compactMoney(d.monthCollected),
                detail:
                    '${Formats.integer(d.monthBottles)} garrafões entregues',
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x5),
          SectionCard(
            title: 'Garrafões consigo',
            subtitle: d.stock == null
                ? 'Sem registo de garrafões'
                : 'Atualizado ${Formats.relative(d.stock!.updatedAt)}',
            child: d.stock == null
                ? Text(
                    'Este entregador ainda não levantou garrafões do armazém.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: tokens.textMuted,
                    ),
                  )
                : Row(
                    children: [
                      _StockFigure('Cheios', d.stock!.fullCount),
                      _StockFigure('Vazios', d.stock!.emptyCount),
                      _StockFigure('Danificados', d.stock!.damagedCount),
                    ],
                  ),
          ),
          const SizedBox(height: JolajuSpacing.x5),
          SectionCard(
            title: 'Últimas entregas',
            subtitle: 'As 15 mais recentes',
            padding: const EdgeInsets.symmetric(horizontal: JolajuSpacing.x5),
            child: DetailList(
              empty: 'Ainda não há entregas atribuídas.',
              children: [
                for (final e in d.deliveries)
                  DeliveryLine(
                    delivery: e,
                    primary: e.clientName.isEmpty ? 'Cliente' : e.clientName,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StockFigure extends StatelessWidget {
  const _StockFigure(this.label, this.value);

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: tokens.textMuted,
            ),
          ),
          const SizedBox(height: JolajuSpacing.x1),
          Text(
            Formats.integer(value),
            style: theme.textTheme.titleLarge?.copyWith(
              color: tokens.textStrong,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
