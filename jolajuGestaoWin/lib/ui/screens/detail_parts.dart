import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/delivery.dart';
import '../widgets/skeleton.dart';
import '../widgets/status_chip.dart';

/// Peças partilhadas pelas páginas de detalhe (cliente e entregador).

/// Cabeçalho: voltar à lista, nome, estado e uma linha de contexto.
class DetailHeader extends StatelessWidget {
  const DetailHeader({
    super.key,
    required this.backLabel,
    required this.onBack,
    required this.title,
    required this.subtitle,
    this.status,
    this.actions = const [],
  });

  final String backLabel;
  final VoidCallback onBack;
  final String title;
  final String subtitle;
  final Widget? status;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: Text(backLabel),
        ),
        const SizedBox(height: JolajuSpacing.x2),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: JolajuSpacing.x4,
          runSpacing: JolajuSpacing.x3,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: tokens.textStrong,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (status != null) ...[
                      const SizedBox(width: JolajuSpacing.x3),
                      status!,
                    ],
                  ],
                ),
                const SizedBox(height: JolajuSpacing.x1),
                Text(
                  subtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ],
            ),
            if (actions.isNotEmpty)
              Wrap(
                spacing: JolajuSpacing.x2,
                runSpacing: JolajuSpacing.x2,
                children: actions,
              ),
          ],
        ),
      ],
    );
  }
}

/// Um indicador simples: valor grande e rótulo por baixo.
class DetailStat extends StatelessWidget {
  const DetailStat({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.detail,
  });

  final String label;
  final String value;

  /// Unidade mostrada mais pequena a seguir ao valor (ex.: AOA).
  final String? unit;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return Container(
      padding: const EdgeInsets.all(JolajuSpacing.x5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: JolajuRadius.allLg,
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: tokens.textMuted,
            ),
          ),
          const SizedBox(height: JolajuSpacing.x2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                text: value,
                children: [
                  if (unit != null)
                    TextSpan(
                      text: ' $unit',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: tokens.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              style: theme.textTheme.headlineSmall?.copyWith(
                color: tokens.textStrong,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: JolajuSpacing.x1),
            Text(
              detail!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Fila de [DetailStat] com a mesma largura; em janelas estreitas, 2 por fila.
class DetailStats extends StatelessWidget {
  const DetailStats({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 760 ? children.length : 2;
        const gap = JolajuSpacing.x5;
        final width = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final c in children) SizedBox(width: width, child: c),
          ],
        );
      },
    );
  }
}

/// Esqueleto da página de detalhe enquanto carrega.
class DetailSkeleton extends StatelessWidget {
  const DetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(JolajuSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Skeleton(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 120, height: 14),
                SizedBox(height: JolajuSpacing.x4),
                SkeletonBox(width: 260, height: 28),
                SizedBox(height: JolajuSpacing.x2),
                SkeletonBox(width: 360, height: 14),
              ],
            ),
          ),
          SizedBox(height: JolajuSpacing.x6),
          KpiRowSkeleton(),
          SizedBox(height: JolajuSpacing.x6),
          Expanded(child: TableSkeleton(rows: 6, columns: 4)),
        ],
      ),
    );
  }
}

/// Linha de uma entrega nas listas de detalhe.
class DeliveryLine extends StatelessWidget {
  const DeliveryLine({
    super.key,
    required this.delivery,
    required this.primary,
  });

  final Delivery delivery;

  /// Texto principal: o cliente (no entregador) ou o entregador (no cliente).
  final String primary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final (tone, icon) = deliveryTone(delivery.status);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x3),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: Text(
              Formats.dateTime(delivery.scheduledAt),
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.textMuted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: JolajuSpacing.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  primary,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: tokens.textStrong,
                  ),
                ),
                Text(
                  '${delivery.code} · ${delivery.bottlesDelivered} garrafão(ões)'
                  '${delivery.amountCollected > 0 ? ' · ${Formats.money(delivery.amountCollected)}' : ''}',
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ],
            ),
          ),
          StatusChip(label: delivery.status.label, tone: tone, icon: icon),
        ],
      ),
    );
  }
}

(SemanticTone, IconData) deliveryTone(DeliveryStatus status) =>
    switch (status) {
      DeliveryStatus.agendada => (SemanticTone.neutral, Icons.schedule),
      DeliveryStatus.emRota => (
        SemanticTone.aqua,
        Icons.local_shipping_outlined,
      ),
      DeliveryStatus.concluida => (
        SemanticTone.success,
        Icons.check_circle_outline,
      ),
      DeliveryStatus.parcial => (SemanticTone.warning, Icons.rule),
      DeliveryStatus.falhada => (SemanticTone.danger, Icons.error_outline),
      DeliveryStatus.remarcada => (SemanticTone.info, Icons.event_repeat),
      DeliveryStatus.cancelada => (SemanticTone.neutral, Icons.cancel_outlined),
    };

/// Lista com divisores dentro de um cartão; vazia, mostra [empty].
class DetailList extends StatelessWidget {
  const DetailList({super.key, required this.children, required this.empty});

  final List<Widget> children;
  final String empty;

  @override
  Widget build(BuildContext context) {
    final tokens = JolajuTokens.of(context);
    if (children.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x4),
        child: Text(
          empty,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: tokens.textMuted),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) Divider(height: 1, color: tokens.borderSubtle),
          children[i],
        ],
      ],
    );
  }
}
