import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../data/models/delivery.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.status,
    this.prazo = Prazo.emDia,
  });

  final DeliveryStatus status;

  /// Prazo das entregas pendentes ("A expirar" / "Expirada").
  final Prazo prazo;

  @override
  Widget build(BuildContext context) {
    if (status == DeliveryStatus.pendente && prazo != Prazo.emDia) {
      final expired = prazo == Prazo.expirada;
      return _chip(
        expired ? 'Expirada' : 'A expirar',
        expired ? AppTheme.errorRed : const Color(0xFFC2410C),
        expired ? AppTheme.errorBg : const Color(0xFFFFEDD5),
        expired ? Icons.event_busy_rounded : Icons.alarm_rounded,
      );
    }
    final (Color textColor, Color bgColor, IconData icon) = switch (status) {
      DeliveryStatus.pendente => (
        AppTheme.warningAmber,
        AppTheme.warningBg,
        Icons.schedule_rounded,
      ),
      DeliveryStatus.entregue => (
        AppTheme.successGreen,
        AppTheme.successBg,
        Icons.check_circle_rounded,
      ),
      DeliveryStatus.naoRealizada => (
        AppTheme.errorRed,
        AppTheme.errorBg,
        Icons.cancel_rounded,
      ),
    };

    return _chip(status.label, textColor, bgColor, icon);
  }

  Widget _chip(String label, Color textColor, Color bgColor, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: textColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: textColor,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
