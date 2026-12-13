import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/auth/auth_controller.dart';

/// Ecrã do operador (perfil OPERATOR). Começa em branco: é aqui que se
/// constrói a área do operador.
class OperatorScreen extends StatelessWidget {
  const OperatorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bem-vindo, operador'),
        actions: [
          TextButton.icon(
            onPressed: auth.logout,
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Sair'),
          ),
        ],
      ),
      body: const SizedBox.expand(),
    );
  }
}
