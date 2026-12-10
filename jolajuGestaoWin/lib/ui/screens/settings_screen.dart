import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../data/repositories/settings_repository.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/section_card.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.onDataChanged});

  final VoidCallback onDataChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _urlController;
  bool _savingUrl = false;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(
      text: context.read<AppDependencies>().api.baseUrl,
    );
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _saveUrl() async {
    final next = _urlController.text.trim();
    if (next.isEmpty) return;
    setState(() => _savingUrl = true);
    final deps = context.read<AppDependencies>();
    deps.api.updateBaseUrl(next);
    await deps.settings.set(SettingsRepository.apiBaseUrlKey, deps.api.baseUrl);
    if (!mounted) return;
    setState(() => _savingUrl = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Endereço da API atualizado para ${deps.api.baseUrl}.')),
    );
  }

  Future<void> _clearLocalData() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Limpar base local',
      message:
          'Esta ação remove os registos operacionais locais e a fila de sincronização deste dispositivo. Não afeta dados já sincronizados no servidor.',
      confirmLabel: 'Limpar dados locais',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final deps = context.read<AppDependencies>();
    await deps.database.clearOperationalData();
    await deps.sync.refreshCounts();
    widget.onDataChanged();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Base local limpa neste dispositivo.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final auth = context.watch<AuthController>();
    final themeMode = context.watch<ThemeModeController>();
    final deps = context.read<AppDependencies>();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(JolajuSpacing.x8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: JolajuSizes.formTwoColumnMax),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionCard(
              title: 'Ligação ao servidor',
              subtitle: 'URL base da API Spring Boot utilizada para login e sincronização',
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _urlController,
                      decoration: const InputDecoration(
                        labelText: 'URL da API',
                        hintText: 'http://localhost:8080',
                      ),
                    ),
                  ),
                  const SizedBox(width: JolajuSpacing.x4),
                  FilledButton(
                    onPressed: _savingUrl ? null : _saveUrl,
                    child: Text(_savingUrl ? 'A guardar...' : 'Guardar URL'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: JolajuSpacing.x5),

            SectionCard(
              title: 'Aparência',
              subtitle: 'Tema da interface de gestão Windows',
              child: SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.light,
                    label: Text('Claro'),
                    icon: Icon(Icons.light_mode_outlined),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    label: Text('Escuro'),
                    icon: Icon(Icons.dark_mode_outlined),
                  ),
                  ButtonSegment(
                    value: ThemeMode.system,
                    label: Text('Sistema'),
                    icon: Icon(Icons.brightness_auto_outlined),
                  ),
                ],
                selected: {themeMode.mode},
                onSelectionChanged: (selection) {
                  themeMode.setMode(selection.first);
                },
              ),
            ),
            const SizedBox(height: JolajuSpacing.x5),

            SectionCard(
              title: 'Sessão e dispositivo',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Utilizador: ${auth.displayName}',
                      style: theme.textTheme.titleSmall),
                  const SizedBox(height: JolajuSpacing.x1),
                  Text('Perfil: ${auth.roleLabel}',
                      style: theme.textTheme.bodyMedium),
                  const SizedBox(height: JolajuSpacing.x1),
                  Text(
                    'Identificador do dispositivo: ${deps.api.deviceId}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.textMuted,
                    ),
                  ),
                  const SizedBox(height: JolajuSpacing.x1),
                  Text(
                    'Aplicação: ${AppConfig.appName} v${AppConfig.appVersion} · Fuso ${AppConfig.timezone}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.textMuted,
                    ),
                  ),
                  const SizedBox(height: JolajuSpacing.x4),
                  Wrap(
                    spacing: JolajuSpacing.x3,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _clearLocalData,
                        icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                        label: const Text('Limpar base local'),
                      ),
                      FilledButton.icon(
                        onPressed: () => auth.logout(),
                        icon: const Icon(Icons.logout_rounded, size: 18),
                        label: const Text('Terminar sessão'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
