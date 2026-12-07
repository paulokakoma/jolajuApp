import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/theme/app_theme.dart';
import '../state/auth_controller.dart';
import '../state/connectivity_controller.dart';
import '../widgets/connection_status_banner.dart';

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

    final connectivity = context.read<ConnectivityController>();
    final auth = context.read<AuthController>();
    final isOnline = await connectivity.refresh();
    if (!mounted) return;

    if (!isOnline) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Sem ligação à internet. Ligue-se para autenticar ou use a biometria.',
            ),
            backgroundColor: AppTheme.warningAmber,
          ),
        );
      return;
    }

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

  void _fillDemoCredentials(String username) {
    _nomeController.text = username;
    _senhaController.text = '1234';
    context.read<AuthController>().clearError();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ConnectionStatusBanner(),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppTheme.deepNavy, AppTheme.primaryBlue],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Column(
                      children: [
                        CircleAvatar(
                          radius: 30,
                          backgroundColor: Colors.white24,
                          child: Icon(
                            Icons.water_drop_rounded,
                            size: 34,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Jolaju Entregador',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Distribuição e controlo de galões',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Iniciar sessão',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _nomeController,
                              textInputAction: TextInputAction.next,
                              onChanged: (_) => auth.clearError(),
                              decoration: const InputDecoration(
                                labelText: 'Nome de utilizador',
                                hintText: 'Ex: carlos',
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
                                hintText: 'Digite a sua senha',
                                prefixIcon: const Icon(Icons.lock_outline_rounded),
                                suffixIcon: IconButton(
                                  tooltip: _obscurePassword
                                      ? 'Mostrar senha'
                                      : 'Ocultar senha',
                                  onPressed: () {
                                    setState(() {
                                      _obscurePassword = !_obscurePassword;
                                    });
                                  },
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
                            if (auth.biometricHardwareAvailable) ...[
                              const SizedBox(height: 8),
                              CheckboxListTile(
                                value: _enableBiometrics,
                                contentPadding: EdgeInsets.zero,
                                controlAffinity: ListTileControlAffinity.leading,
                                title: const Text(
                                  'Ativar entrada rápida com biometria',
                                  style: TextStyle(fontSize: 13.5),
                                ),
                                onChanged: auth.isLoading
                                    ? null
                                    : (val) {
                                        setState(() {
                                          _enableBiometrics = val ?? false;
                                        });
                                      },
                              ),
                            ],
                            if (auth.errorMessage != null) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppTheme.errorBg,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.error_outline_rounded,
                                      color: AppTheme.errorRed,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        auth.errorMessage!,
                                        style: const TextStyle(
                                          color: AppTheme.errorRed,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 18),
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
                            if (auth.canUseBiometricLogin) ...[
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed:
                                    auth.isLoading ? null : _submitBiometricLogin,
                                icon: const Icon(Icons.fingerprint_rounded, size: 22),
                                label: Text(
                                  'Entrar com Biometria (${auth.biometricDriver!.username})',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.softAqua,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Contas de teste (modo local sem backend)',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.deepNavy,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            ActionChip(
                              label: const Text('carlos / 1234'),
                              onPressed: () => _fillDemoCredentials('carlos'),
                            ),
                            ActionChip(
                              label: const Text('ana / 1234'),
                              onPressed: () => _fillDemoCredentials('ana'),
                            ),
                            ActionChip(
                              label: const Text('jolaju / 1234'),
                              onPressed: () => _fillDemoCredentials('jolaju'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
          ],
        ),
      ),
    );
  }
}
