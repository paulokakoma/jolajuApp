import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api/api_error.dart';
import '../../core/theme/app_theme.dart';
import '../../data/sync/outbox_sync.dart';

/// Durações e curvas de movimento usadas em toda a app (sem valores soltos).
abstract final class Motion {
  static const Duration quick = Duration(milliseconds: 180);
  static const Duration base = Duration(milliseconds: 260);
  static const Curve easeOut = Curves.easeOutCubic;

  /// Respeita a opção do sistema "reduzir movimento".
  static Duration of(BuildContext context, Duration value) =>
      MediaQuery.maybeDisableAnimationsOf(context) == true
      ? Duration.zero
      : value;
}

/// Cartão de secção com título, ação opcional e conteúdo.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.title,
    this.action,
    this.padding = const EdgeInsets.all(16),
  });

  final String? title;
  final Widget? action;
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    // Material (e não uma caixa decorada): os ListTile lá dentro pintam o
    // fundo e o efeito de toque nele.
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null || action != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title ?? '',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  ?action,
                ],
              ),
            ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// Etiqueta de estado com ícone (nunca só cor).
class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {super.key, required this.tone, this.icon});

  final String label;
  final Tone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = tone.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

enum Tone {
  success,
  warning,
  danger,
  info,
  neutral;

  (Color, Color) get colors => switch (this) {
    Tone.success => (AppTheme.successBg, AppTheme.success),
    Tone.warning => (AppTheme.warningBg, AppTheme.warning),
    Tone.danger => (AppTheme.dangerBg, AppTheme.danger),
    Tone.info => (AppTheme.infoBg, AppTheme.info),
    Tone.neutral => (AppTheme.softBlue, AppTheme.textSecondary),
  };
}

/// Estado vazio ou de erro, com ação opcional.
class MessageView extends StatelessWidget {
  const MessageView({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 36, color: AppTheme.textSecondary),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.textSecondary),
            ),
          ],
          if (actionLabel != null) ...[
            const SizedBox(height: 16),
            OutlinedButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    );
  }
}

/// Texto do erro para o utilizador.
String errorText(Object error) {
  if (error is ApiException) {
    return error.isNetworkError
        ? 'Sem ligação ao servidor. Verifique a internet e tente de novo.'
        : error.message;
  }
  return 'Ocorreu um erro inesperado.';
}

/// Carrega dados de forma assíncrona, com puxar-para-atualizar, esqueleto
/// enquanto carrega e recarga automática quando a fila de envio é aceite.
class AsyncView<T> extends StatefulWidget {
  const AsyncView({super.key, required this.load, required this.builder});

  final Future<T> Function() load;
  final Widget Function(
    BuildContext context,
    T data,
    Future<void> Function() reload,
  )
  builder;

  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  late Future<T> _future;
  int _seenRevision = -1;

  @override
  void initState() {
    super.initState();
    _future = widget.load();
  }

  Future<void> _reload() async {
    final next = widget.load();
    // Bloco (não seta): a seta devolveria o Future e o Flutter recusa.
    setState(() {
      _future = next;
    });
    try {
      await next;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final revision = context.select<OutboxSync, int>((s) => s.revision);
    if (_seenRevision == -1) {
      _seenRevision = revision;
    } else if (revision != _seenRevision) {
      _seenRevision = revision;
      _future = widget.load();
    }

    return FutureBuilder<T>(
      future: _future,
      builder: (context, snapshot) {
        final Widget child;
        if (snapshot.hasData) {
          child = RefreshIndicator(
            onRefresh: _reload,
            child: widget.builder(context, snapshot.data as T, _reload),
          );
        } else if (snapshot.hasError) {
          child = ListView(
            children: [
              MessageView(
                icon: Icons.cloud_off_outlined,
                title: 'Não foi possível carregar',
                message: errorText(snapshot.error!),
                actionLabel: 'Tentar novamente',
                onAction: _reload,
              ),
            ],
          );
        } else {
          child = const _Skeleton();
        }
        return AnimatedSwitcher(
          duration: Motion.of(context, Motion.base),
          switchInCurve: Motion.easeOut,
          child: KeyedSubtree(
            key: ValueKey(
              snapshot.hasData
                  ? 'data'
                  : snapshot.hasError
                  ? 'error'
                  : 'loading',
            ),
            child: child,
          ),
        );
      },
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        for (final h in const [96.0, 64.0, 64.0, 64.0, 64.0])
          Container(
            height: h,
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: AppTheme.softBlue,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
      ],
    );
  }
}

/// Mostra o resultado de uma ação numa snackbar.
void notify(
  BuildContext context,
  String message, {
  bool error = false,
  bool success = false,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error
            ? AppTheme.danger
            : (success ? AppTheme.success : null),
      ),
    );
}

/// Valor que muda com transição suave (contagem animada).
class AnimatedAmount extends StatelessWidget {
  const AnimatedAmount({
    super.key,
    required this.value,
    required this.format,
    this.style,
  });

  final double value;
  final String Function(double) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value),
      duration: Motion.of(context, const Duration(milliseconds: 600)),
      curve: Motion.easeOut,
      builder: (context, v, _) => Text(format(v), style: style),
    );
  }
}

/// Botão de sincronizar (nuvem), igual em todos os ecrãs. Responde sempre:
/// verde quando tudo foi enviado, vermelho com o motivo quando falha.
class SyncButton extends StatelessWidget {
  const SyncButton({super.key, this.includeProblems = false});

  /// Conta também os envios recusados no número da nuvem.
  final bool includeProblems;

  @override
  Widget build(BuildContext context) {
    final sync = context.watch<OutboxSync>();
    final waiting = sync.pending + (includeProblems ? sync.problems : 0);
    return IconButton(
      tooltip: waiting > 0 ? '$waiting por enviar' : 'Sincronizado',
      onPressed: sync.syncing
          ? null
          : () async {
              await sync.sync();
              if (!context.mounted) return;
              final error = sync.lastError;
              notify(
                context,
                error ??
                    (sync.pending == 0
                        ? 'Sistema sincronizado'
                        : '${sync.pending} por enviar'),
                error: error != null,
                success: error == null && sync.pending == 0,
              );
            },
      icon: sync.syncing
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            )
          : Badge(
              isLabelVisible: waiting > 0,
              label: Text('$waiting'),
              backgroundColor: AppTheme.warning,
              child: Icon(
                waiting > 0
                    ? Icons.cloud_upload_outlined
                    : Icons.cloud_done_outlined,
                color: waiting > 0 ? AppTheme.warning : null,
              ),
            ),
    );
  }
}
