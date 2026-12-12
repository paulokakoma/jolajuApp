import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../state/auth_controller.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nomeController = TextEditingController();
  final _senhaController = TextEditingController();
  bool _obscurePassword = true;
  bool _enableBiometrics = true;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthController>();
    if (auth.biometricDriver != null) {
      _nomeController.text = auth.biometricDriver!.username;
      _enableBiometrics = auth.biometricEnabled;
    } else {
      _enableBiometrics = auth.biometricHardwareAvailable;
    }
  }

  @override
  void dispose() {
    _nomeController.dispose();
    _senhaController.dispose();
    super.dispose();
  }

  Future<void> _submitLogin() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    // Com ou sem internet: sem rede, a senha é validada neste telefone.
    final auth = context.read<AuthController>();
    await auth.login(
      nome: _nomeController.text,
      senha: _senhaController.text,
      ativarBiometria: _enableBiometrics,
    );
  }

  Future<void> _submitBiometricLogin() async {
    FocusScope.of(context).unfocus();
    await context.read<AuthController>().loginWithBiometrics();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Logo original, sobre branco.
                    Image.asset(
                      'assets/branding/logo.png',
                      height: 120,
                      fit: BoxFit.contain,
                      semanticLabel: 'Jolaju',
                    ),
                    const SizedBox(height: 40),
                    TextFormField(
                      controller: _nomeController,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => auth.clearError(),
                      decoration: const InputDecoration(
                        labelText: 'Nome de utilizador',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Informe o seu nome';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _senhaController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submitLogin(),
                      onChanged: (_) => auth.clearError(),
                      decoration: InputDecoration(
                        labelText: 'Senha',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? 'Mostrar senha'
                              : 'Ocultar senha',
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Informe a senha';
                        }
                        return null;
                      },
                    ),
                    if (auth.errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        auth.errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppTheme.errorRed,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: auth.isLoading ? null : _submitLogin,
                      child: auth.isLoading
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Entrar'),
                    ),
                    // Biometria. Sem leitor ou sem biometria ativada, o toque
                    // mostra a explicação na mensagem de erro.
                    ...[
                      const SizedBox(height: 28),
                      Center(
                        child: IconButton(
                          tooltip: 'Entrar com biometria',
                          iconSize: 52,
                          color: AppTheme.primaryBlue,
                          onPressed: auth.isLoading
                              ? null
                              : _submitBiometricLogin,
                          icon: const Icon(Icons.fingerprint_rounded),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
