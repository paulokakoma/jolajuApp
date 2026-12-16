import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/client.dart';
import '../../data/repositories/sms_repository.dart';
import '../widgets/empty_state.dart';
import '../widgets/jolaju_snackbar.dart';
import '../widgets/status_chip.dart';

/// Para quem vai o SMS.
enum _Target { client, block, all }

/// Mensagens SMS aos clientes (MIMO), em vez do WhatsApp. Escreve-se aqui;
/// fica na fila e o servidor envia quando se sincroniza. Os clientes não
/// respondem (SMS só de leitura).
class SmsScreen extends StatefulWidget {
  const SmsScreen({super.key, required this.onDataChanged});

  final VoidCallback onDataChanged;

  @override
  State<SmsScreen> createState() => _SmsScreenState();
}

class _SmsScreenState extends State<SmsScreen> {
  static const _pageSize = 7;

  /// Um SMS tem até 160 caracteres (153 por parte quando é mais longo).
  static const _single = 160;
  static const _part = 153;

  final _text = TextEditingController();
  final _block = TextEditingController();
  final _search = TextEditingController();
  _Target _target = _Target.client;
  Client? _client;
  List<Client> _matches = const [];
  List<SmsMessageRow>? _history;
  int _page = 0;
  bool _sending = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [_text, _block, _search]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final history = await context.read<AppDependencies>().sms.history();
    if (mounted) setState(() => _history = history);
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      final term = q.trim();
      final found = term.length < 2
          ? const <Client>[]
          : await context.read<AppDependencies>().clients.list(
              query: term,
              limit: 6,
            );
      if (mounted) setState(() => _matches = found);
    });
  }

  int get _parts {
    final n = _text.text.trim().length;
    if (n == 0) return 0;
    return n <= _single ? 1 : (n / _part).ceil();
  }

  Future<void> _send() async {
    final deps = context.read<AppDependencies>();
    final text = _text.text.trim();
    if (text.isEmpty) {
      showJolajuSnack(context, 'Escreva a mensagem.', icon: Icons.info_outline);
      return;
    }
    final List<SmsRecipient> recipients = switch (_target) {
      _Target.client =>
        _client == null
            ? const []
            : [
                SmsRecipient(
                  phone: _client!.phone,
                  clientId: _client!.id,
                  clientName: _client!.name,
                ),
              ],
      _Target.block => await deps.sms.clients(block: _block.text.trim()),
      _Target.all => await deps.sms.clients(),
    };
    if (!mounted) return;
    if (recipients.isEmpty) {
      showJolajuSnack(
        context,
        _target == _Target.client
            ? 'Escolha o cliente.'
            : 'Não há clientes com telefone para este envio.',
        icon: Icons.info_outline,
      );
      return;
    }
    if (recipients.length > 1) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Enviar a ${recipients.length} clientes?'),
          content: Text(
            'Cada cliente recebe um SMS ($_parts '
            '${_parts == 1 ? 'crédito' : 'créditos'} por cliente).',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Enviar'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _sending = true);
    final count = await deps.sms.queue(recipients, text);
    unawaited(deps.sync.refreshCounts());
    if (!mounted) return;
    setState(() {
      _sending = false;
      _text.clear();
      _page = 0;
    });
    widget.onDataChanged();
    await _load();
    if (mounted) {
      showJolajuSnack(
        context,
        count == 1
            ? 'SMS na fila. Segue ao sincronizar.'
            : '$count SMS na fila. Seguem ao sincronizar.',
        icon: Icons.sms_outlined,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);

    final compose = Container(
      padding: const EdgeInsets.all(JolajuSpacing.x5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: JolajuRadius.allLg,
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Nova mensagem',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: JolajuSpacing.x4),
          SegmentedButton<_Target>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: _Target.client,
                icon: Icon(Icons.person_outline),
                label: Text('Cliente'),
              ),
              ButtonSegment(
                value: _Target.block,
                icon: Icon(Icons.grid_view_rounded),
                label: Text('Quadra'),
              ),
              ButtonSegment(
                value: _Target.all,
                icon: Icon(Icons.groups_outlined),
                label: Text('Todos'),
              ),
            ],
            selected: {_target},
            onSelectionChanged: (v) => setState(() => _target = v.first),
          ),
          const SizedBox(height: JolajuSpacing.x3),
          if (_target == _Target.client) ...[
            if (_client != null)
              InputChip(
                avatar: const Icon(Icons.person, size: 18),
                label: Text('${_client!.name} · ${_client!.phone}'),
                onDeleted: () => setState(() => _client = null),
              )
            else ...[
              TextField(
                controller: _search,
                onChanged: _onSearch,
                decoration: const InputDecoration(
                  hintText: 'Procurar cliente (nome, telefone ou código)',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
              for (final c in _matches)
                Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    dense: true,
                    leading: const Icon(Icons.person_outline),
                    title: Text(c.name),
                    subtitle: Text('${c.phone} · Quadra ${c.block}'),
                    onTap: () => setState(() {
                      _client = c;
                      _matches = const [];
                      _search.clear();
                    }),
                  ),
                ),
            ],
          ] else if (_target == _Target.block)
            TextField(
              controller: _block,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Número da quadra',
                prefixIcon: Icon(Icons.grid_view_rounded),
              ),
            )
          else
            Text(
              'Todos os clientes ativos com telefone.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: tokens.textMuted,
              ),
            ),
          const SizedBox(height: JolajuSpacing.x4),
          TextField(
            controller: _text,
            minLines: 4,
            maxLines: 8,
            maxLength: 640,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Mensagem',
              alignLabelWithHint: true,
              helperText: _parts == 0
                  ? 'Os clientes não respondem a estes SMS.'
                  : '$_parts ${_parts == 1 ? 'SMS' : 'SMS (partes)'} por cliente',
            ),
          ),
          const SizedBox(height: JolajuSpacing.x3),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: _sending ? null : _send,
              icon: const Icon(Icons.send_rounded),
              label: Text(_sending ? 'A preparar…' : 'Enviar SMS'),
            ),
          ),
        ],
      ),
    );

    final history = _history;
    final pages = history == null ? 0 : (history.length / _pageSize).ceil();
    final list = Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: JolajuRadius.allLg,
        border: Border.all(color: tokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(JolajuSpacing.x5),
            child: Text(
              'Enviadas',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Divider(height: 1, color: tokens.borderSubtle),
          if (history == null)
            const Padding(
              padding: EdgeInsets.all(JolajuSpacing.x6),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (history.isEmpty)
            const Padding(
              padding: EdgeInsets.all(JolajuSpacing.x6),
              child: EmptyState(
                icon: Icons.sms_outlined,
                title: 'Ainda sem SMS',
                message: 'As mensagens enviadas aos clientes aparecem aqui.',
              ),
            )
          else ...[
            for (final m in history.skip(_page * _pageSize).take(_pageSize))
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  title: Text(m.clientName ?? m.phone),
                  subtitle: Text(
                    '${Formats.dateTime(m.createdAt)} · ${m.text}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: _statusChip(m),
                ),
              ),
            if (pages > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('Página ${_page + 1} de $pages'),
                  IconButton(
                    onPressed: _page > 0 ? () => setState(() => _page--) : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  IconButton(
                    onPressed: _page + 1 < pages
                        ? () => setState(() => _page++)
                        : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
          ],
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 980;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(JolajuSpacing.x6),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 420, child: compose),
                    const SizedBox(width: JolajuSpacing.x5),
                    Expanded(child: list),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    compose,
                    const SizedBox(height: JolajuSpacing.x5),
                    list,
                  ],
                ),
        );
      },
    );
  }

  static Widget _statusChip(SmsMessageRow m) => switch (m.status) {
    'ENVIADA' => const StatusChip(
      label: 'Enviada',
      tone: SemanticTone.success,
      icon: Icons.check_circle_outline,
    ),
    'FALHADA' => Tooltip(
      message: m.error ?? 'Falhou',
      child: const StatusChip(
        label: 'Falhou',
        tone: SemanticTone.danger,
        icon: Icons.error_outline,
      ),
    ),
    _ => const StatusChip(
      label: 'Na fila',
      tone: SemanticTone.warning,
      icon: Icons.schedule,
    ),
  };
}
