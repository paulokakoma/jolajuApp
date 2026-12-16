import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../data/models/delivery.dart';
import 'status_badge.dart';

class DeliveryCard extends StatelessWidget {
  const DeliveryCard({super.key, required this.delivery, required this.onTap});

  final Delivery delivery;
  final VoidCallback onTap;

  String _formatDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final registeredGallons = delivery.codigosGalaoesRegistados;

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          delivery.nomeCliente,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              Icons.phone_outlined,
                              size: 15,
                              color: AppTheme.textSecondary,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              delivery.telefone,
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(status: delivery.status, prazo: delivery.prazo),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.scaffoldBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(
                      delivery.tipoMorada.usesCasaOnly
                          ? Icons.home_outlined
                          : Icons.apartment_rounded,
                      size: 18,
                      color: AppTheme.primaryBlue,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            delivery.tipoMorada.label,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primaryBlue,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            delivery.enderecoFormatado,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (delivery.status == DeliveryStatus.pendente &&
                  delivery.dataAgendada != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(
                      Icons.event_outlined,
                      size: 16,
                      color: AppTheme.primaryBlue,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${delivery.remarcada ? 'Remarcada' : 'Agendada'} para ${_formatDate(delivery.dataAgendada!)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.primaryBlue,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Possui: ${registeredGallons.isEmpty ? '-' : registeredGallons.join(', ')}  →  Recebe: ${delivery.galaoReceber.trim().isNotEmpty ? delivery.galaoReceber : delivery.descricao.isNotEmpty ? delivery.descricao : '-'}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                  if (!delivery.isSynced)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.warningBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.cloud_upload_outlined,
                            size: 13,
                            color: AppTheme.warningAmber,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Local',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.warningAmber,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (delivery.status == DeliveryStatus.entregue) ...[
                const SizedBox(height: 6),
                Text(
                  delivery.garrafaoVazioRecolhido
                      ? 'Garrafões vazios recolhidos: ${delivery.qtdGarrafoesVaziosRecolhidos}${delivery.galaoesVaziosRecolhidos.isEmpty ? '' : ' (${delivery.galaoesVaziosRecolhidos.join(', ')})'}'
                      : 'Sem recolha de garrafão vazio',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.successGreen,
                  ),
                ),
              ] else if (delivery.status == DeliveryStatus.naoRealizada &&
                  delivery.motivoNaoRealizacao != null &&
                  delivery.motivoNaoRealizacao!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Motivo: ${delivery.motivoNaoRealizacao}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.errorRed,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
