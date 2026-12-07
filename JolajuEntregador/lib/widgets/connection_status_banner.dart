import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../state/connectivity_controller.dart';

class ConnectionStatusBanner extends StatelessWidget {
  const ConnectionStatusBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final connectivity = context.watch<ConnectivityController>();
    if (connectivity.isOnline) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      color: AppTheme.errorBg,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const Icon(
            Icons.wifi_off_rounded,
            size: 18,
            color: AppTheme.errorRed,
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Sem ligação à internet • Modo offline ativo',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.errorRed,
              ),
            ),
          ),
          TextButton(
            onPressed: connectivity.isChecking ? null : connectivity.refresh,
            child: connectivity.isChecking
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Verificar'),
          ),
        ],
      ),
    );
  }
}
