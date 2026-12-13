import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/auth/session_controller.dart';

/// Ecrã do operador (perfil OPERATOR). Começa em branco: é aqui que se
/// constrói a área do operador.
class OperatorScreen extends StatelessWidget {
  const OperatorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.read<SessionController>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bem-vindo, operador'),
        actions: [
          IconButton(
            tooltip: 'Sair',
            onPressed: session.logout,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: const SizedBox.expand(),
    );
  }
}
