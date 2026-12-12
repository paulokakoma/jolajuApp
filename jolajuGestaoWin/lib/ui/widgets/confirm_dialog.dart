import 'package:material_ui/material_ui.dart';

import '../../core/theme/jolaju_theme.dart';

/// Diálogo de confirmação para ações irreversíveis ou com rasto. O título é
/// a pergunta com o verbo exato; o corpo explica a consequência e o que fica
/// no histórico; o botão de confirmar repete o verbo. "Cancelar" é `ghost` e
/// fica à esquerda. `Esc` fecha.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirmar',
  String cancelLabel = 'Cancelar',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => _ConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
    ),
  );
  return result == true;
}

/// Como [showConfirmDialog], mas pede um motivo obrigatório (estornos,
/// cancelamentos). Devolve o motivo, ou `null` se a pessoa cancelar.
Future<String?> showReasonDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String reasonLabel = 'Motivo',
  String cancelLabel = 'Cancelar',
  bool destructive = true,
}) {
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => _ConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
      reasonLabel: reasonLabel,
    ),
  );
}

class _ConfirmDialog extends StatefulWidget {
  const _ConfirmDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.destructive,
    this.reasonLabel,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;
  final String? reasonLabel;

  @override
  State<_ConfirmDialog> createState() => _ConfirmDialogState();
}

class _ConfirmDialogState extends State<_ConfirmDialog> {
  final _reason = TextEditingController();
  bool _showError = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _confirm() {
    if (widget.reasonLabel == null) {
      Navigator.of(context).pop(true);
      return;
    }
    final reason = _reason.text.trim();
    if (reason.isEmpty) {
      setState(() => _showError = true);
      return;
    }
    Navigator.of(context).pop(reason);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);

    return AlertDialog(
      title: Text(widget.title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: JolajuSizes.dialogSm),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: tokens.textBody,
              ),
            ),
            if (widget.reasonLabel != null) ...[
              const SizedBox(height: JolajuSpacing.x4),
              TextField(
                controller: _reason,
                autofocus: true,
                onSubmitted: (_) => _confirm(),
                onChanged: (_) {
                  if (_showError) setState(() => _showError = false);
                },
                decoration: InputDecoration(
                  label: Text.rich(
                    TextSpan(
                      text: widget.reasonLabel,
                      children: [
                        TextSpan(
                          text: ' *',
                          style: TextStyle(color: tokens.danger),
                        ),
                      ],
                    ),
                  ),
                  errorText: _showError
                      ? 'Escreva o motivo. Fica no histórico do registo.'
                      : null,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: tokens.textBody),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          style: widget.destructive
              ? FilledButton.styleFrom(
                  backgroundColor: tokens.danger,
                  foregroundColor: tokens.onDanger,
                )
              : null,
          onPressed: _confirm,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
