import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/update/update_service.dart';
import '../../core/theme/jolaju_theme.dart';

/// Aviso de versão nova na barra de cima. Aparece só quando há atualização;
/// na primeira vez abre a janela, depois fica o botão para quando o
/// utilizador quiser atualizar.
class UpdateButton extends StatefulWidget {
  const UpdateButton({super.key});

  @override
  State<UpdateButton> createState() => _UpdateButtonState();
}

class _UpdateButtonState extends State<UpdateButton> {
  /// A janela automática aparece uma vez por arranque.
  static bool _announced = false;
  AppUpdate? _update;

  @override
  void initState() {
    super.initState();
    if (!Platform.isWindows) return;
    UpdateService.check().then((update) {
      if (!mounted || update == null) return;
      setState(() => _update = update);
      if (!_announced) {
        _announced = true;
        _open();
      }
    });
  }

  Future<void> _open() async {
    final update = _update;
    if (update == null) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UpdateDialog(update: update),
    );
  }

  @override
  Widget build(BuildContext context) {
    final update = _update;
    if (update == null) return const SizedBox.shrink();
    final tokens = JolajuTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: JolajuSpacing.x3),
      child: FilledButton.tonalIcon(
        style: FilledButton.styleFrom(
          backgroundColor: tokens.success.withValues(alpha: 0.14),
          foregroundColor: tokens.success,
        ),
        onPressed: _open,
        icon: const Icon(Icons.system_update_alt_rounded, size: 18),
        label: Text('Atualizar para ${update.version}'),
      ),
    );
  }
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.update});

  final AppUpdate update;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  double? _progress;
  String? _error;

  Future<void> _install() async {
    setState(() {
      _progress = 0;
      _error = null;
    });
    try {
      final path = await UpdateService.download(
        widget.update,
        (v) => mounted ? setState(() => _progress = v) : null,
      );
      if (!await UpdateService.isSignedByJolaju(path)) {
        if (mounted) {
          setState(() {
            _progress = null;
            _error =
                'O ficheiro descarregado não tem a assinatura da Jolaju. '
                'Não foi instalado.';
          });
        }
        return;
      }
      await UpdateService.install(path);
    } catch (_) {
      if (mounted) {
        setState(() {
          _progress = null;
          _error = 'Não foi possível descarregar. Verifique a ligação.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final update = widget.update;
    final busy = _progress != null;
    return AlertDialog(
      icon: Icon(
        Icons.system_update_alt_rounded,
        color: tokens.success,
        size: 40,
      ),
      title: Text('Nova versão ${update.version}'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Tem a versão ${AppConfig.appVersion}. Pode atualizar agora ou '
              'mais tarde, pelo botão na barra de cima. Os dados deste '
              'computador ficam como estão.',
              style: theme.textTheme.bodyMedium,
            ),
            if (update.notes.isNotEmpty) ...[
              const SizedBox(height: JolajuSpacing.x4),
              Text(
                'Novidades',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: JolajuSpacing.x2),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 180),
                child: SingleChildScrollView(
                  child: Text(
                    update.notes,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tokens.textMuted,
                    ),
                  ),
                ),
              ),
            ],
            if (busy) ...[
              const SizedBox(height: JolajuSpacing.x4),
              LinearProgressIndicator(value: _progress),
              const SizedBox(height: JolajuSpacing.x2),
              Text(
                'A descarregar… ${((_progress ?? 0) * 100).round()}%',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: JolajuSpacing.x3),
              Text(_error!, style: TextStyle(color: tokens.danger)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Mais tarde'),
        ),
        FilledButton.icon(
          onPressed: busy ? null : _install,
          icon: const Icon(Icons.download_rounded),
          label: const Text('Atualizar agora'),
        ),
      ],
    );
  }
}
