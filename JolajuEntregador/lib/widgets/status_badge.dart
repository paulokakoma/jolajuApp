import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../data/models/delivery.dart';

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});

  final DeliveryStatus status;

  @override
  Widget build(BuildContext context) {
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
            status.label,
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
