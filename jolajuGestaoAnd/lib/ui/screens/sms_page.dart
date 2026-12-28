import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../core/utils/formatters.dart';
import '../../data/remote/gestao_api.dart';
import '../widgets/common.dart';
import '../widgets/details_page.dart';

/// Um SMS tem até 160 caracteres (153 por parte quando é mais longo).
int smsParts(String text) {
  final n = text.trim().length;
  if (n == 0) return 0;
  return n <= 160 ? 1 : (n / 153).ceil();
}

/// SMS a um só cliente (botão na página do cliente).
Future<void> sendSmsToClient(BuildContext context, Json client) async {
  final text = TextEditingController();
  final message = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: StatefulBuilder(
        builder: (context, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'SMS para ${client.str('name')}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            Text(client.str('phone')),
            const SizedBox(height: 12),
            TextField(
              controller: text,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              maxLength: 640,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Mensagem',
                alignLabelWithHint: true,
                helperText: smsParts(text.text) == 0
                    ? 'O cliente não responde a este SMS.'
                    : '${smsParts(text.text)} SMS',
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: text.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop(context, text.text),
              icon: const Icon(Icons.send_rounded),
              label: const Text('Enviar SMS'),
            ),
          ],
        ),
      ),
    ),
  );
  if (message == null || !context.mounted) return;
  final services = context.read<AppServices>();
  await services.api.queueSms([client], message);
  if (context.mounted) notify(context, 'SMS na fila. Segue ao sincronizar.');
}

enum _Target { client, phone, block, all }

/// Números escritos à mão (separados por vírgula, ponto e vírgula ou linha),
/// sem o 244 e sem repetidos. Só números angolanos (9 e mais 8 dígitos).
List<String> _numbers(String raw) {
  final out = <String>{};
  for (final part in raw.split(RegExp(r'[,;\n]+'))) {
    var n = part.replaceAll(RegExp(r'[^0-9]'), '');
    if (n.startsWith('244') && n.length == 12) n = n.substring(3);
    if (RegExp(r'^9\d{8}$').hasMatch(n)) out.add(n);
  }
  return out.toList();
}

/// Mensagens SMS aos clientes (MIMO). Escreve-se aqui; fica na fila e o
/// servidor envia quando se sincroniza. Os clientes não respondem.
class SmsPage extends StatefulWidget {
  const SmsPage({super.key});

  @override
  State<SmsPage> createState() => _SmsPageState();
}

class _SmsPageState extends State<SmsPage> {
  static const _pageSize = 10;

  final _text = TextEditingController();
  final _block = TextEditingController();
  final _phones = TextEditingController();
  final _search = TextEditingController();
  _Target _target = _Target.client;
  Json? _client;
  List<Json> _matches = const [];
  List<Json>? _history;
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
    for (final c in [_text, _block, _search, _phones]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final history = await context.read<AppServices>().api.smsHistory();
    if (mounted) setState(() => _history = history);
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      final term = q.trim();
      final found = term.length < 2
          ? const <Json>[]
          : await context.read<AppServices>().api.clients(
              query: term,
              limit: 6,
            );
      if (mounted) setState(() => _matches = found);
    });
  }

  Future<void> _send() async {
    final services = context.read<AppServices>();
    final api = services.api;
    final text = _text.text.trim();
    if (text.isEmpty) {
      notify(context, 'Escreva a mensagem.', error: true);
      return;
    }
    final recipients = switch (_target) {
      _Target.client => _client == null ? const <Json>[] : [_client!],
      _Target.phone => [
        for (final n in _numbers(_phones.text)) <String, dynamic>{'phone': n},
      ],
      _Target.block => await api.smsClients(block: _block.text.trim()),
      _Target.all => await api.smsClients(),
    };
    if (!mounted) return;
    if (recipients.isEmpty) {
      notify(context, switch (_target) {
        _Target.client => 'Escolha o cliente.',
        _Target.phone => 'Escreva um número válido (ex.: 923 456 789).',
        _ => 'Não há clientes com telefone para este envio.',
      }, error: true);
      return;
    }
    final parts = smsParts(text);
    if (recipients.length > 1) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Enviar a ${recipients.length} números?'),
          content: Text(
            'Cada cliente recebe um SMS ($parts '
            '${parts == 1 ? 'crédito' : 'créditos'} por cliente).',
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
    final count = await api.queueSms(recipients, text);
    if (!mounted) return;
    setState(() {
      _sending = false;
      _text.clear();
      _phones.clear();
      _page = 0;
    });
    await _load();
    if (mounted) {
      notify(
        context,
        count == 1
            ? 'SMS na fila. Segue ao sincronizar.'
            : '$count SMS na fila. Seguem ao sincronizar.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final parts = smsParts(_text.text);
    final history = _history;
    final pages = history == null ? 0 : (history.length / _pageSize).ceil();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Nova mensagem',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              SegmentedButton<_Target>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: _Target.client, label: Text('Cliente')),
                  ButtonSegment(value: _Target.phone, label: Text('Número')),
                  ButtonSegment(value: _Target.block, label: Text('Quadra')),
                  ButtonSegment(value: _Target.all, label: Text('Todos')),
                ],
                selected: {_target},
                onSelectionChanged: (v) => setState(() => _target = v.first),
              ),
              const SizedBox(height: 12),
              if (_target == _Target.client) ...[
                if (_client != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: InputChip(
                      avatar: const Icon(Icons.person, size: 18),
                      label: Text(
                        '${_client!.str('name')} · ${_client!.str('phone')}',
                      ),
                      onDeleted: () => setState(() => _client = null),
                    ),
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
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.person_outline),
                      title: Text(c.str('name')),
                      subtitle: Text(
                        '${c.str('phone')} · Quadra ${c.str('block')}',
                      ),
                      onTap: () => setState(() {
                        _client = c;
                        _matches = const [];
                        _search.clear();
                      }),
                    ),
                ],
              ] else if (_target == _Target.phone)
                TextField(
                  controller: _phones,
                  keyboardType: TextInputType.phone,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Números',
                    helperText: 'Para quem não está na lista. Vários: separe com vírgula.',
                    prefixIcon: Icon(Icons.dialpad_rounded),
                  ),
                )
              else if (_target == _Target.block)
                TextField(
                  controller: _block,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Número da quadra',
                    prefixIcon: Icon(Icons.grid_view_rounded),
                  ),
                )
              else
                const Text('Todos os clientes ativos com telefone.'),
              const SizedBox(height: 12),
              TextField(
                controller: _text,
                minLines: 4,
                maxLines: 8,
                maxLength: 640,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Mensagem',
                  alignLabelWithHint: true,
                  helperText: parts == 0
                      ? 'Os clientes não respondem a estes SMS.'
                      : '$parts ${parts == 1 ? 'SMS' : 'SMS (partes)'} por cliente',
                ),
              ),
              const SizedBox(height: 8),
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
        ),
        const SizedBox(height: 16),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Enviadas',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              const Divider(height: 1),
              if (history == null)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (history.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Ainda sem SMS. As mensagens enviadas aos clientes '
                    'aparecem aqui.',
                    textAlign: TextAlign.center,
                  ),
                )
              else ...[
                for (final m in history.skip(_page * _pageSize).take(_pageSize))
                  ListTile(
                    onTap: () => _open(m),
                    title: Text((m['clientName'] as String?) ?? m.str('phone')),
                    subtitle: Text(
                      '${Formatters.dateTime(m.date('createdAt'))} · '
                      '${m.str('text')}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: _status(m),
                  ),
                if (pages > 1)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text('Página ${_page + 1} de $pages'),
                      IconButton(
                        onPressed: _page > 0
                            ? () => setState(() => _page--)
                            : null,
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
        ),
      ],
    );
  }

  /// Detalhes de uma mensagem: texto, motivo da falha e reenviar.
  void _open(Json m) {
    final (label, tone, icon) = _state(m);
    openDetails(
      context,
      title: (m['clientName'] as String?) ?? m.str('phone'),
      subtitle: m['clientName'] == null
          ? 'Número fora da lista de clientes'
          : m.str('phone'),
      status: (label, tone, icon),
      actions: [
        DetailAction(
          'Enviar outra vez',
          Icons.send_rounded,
          primary: true,
          onPressed: () async {
            await context.read<AppServices>().api.queueSms([
              {'id': m.str('clientId'), 'phone': m.str('phone')},
            ], m.str('text'));
            await _load();
            if (mounted) notify(context, 'SMS na fila. Segue ao sincronizar.');
            return true;
          },
        ),
      ],
      fields: [
        ('Mensagem', m.str('text')),
        ('Escrita em', Formatters.dateTime(m.date('createdAt'))),
        if (m.str('error').isNotEmpty) ('Motivo', m.str('error')),
      ],
    );
  }

  static (String, Tone, IconData) _state(Json m) => switch (m.str('status')) {
    'ENVIADA' => ('Enviada', Tone.success, Icons.check_circle_outline),
    'FALHADA' => ('Não enviada', Tone.danger, Icons.error_outline),
    _ when m.str('error').isNotEmpty => (
      'Não enviada',
      Tone.danger,
      Icons.error_outline,
    ),
    _ => ('Na fila', Tone.warning, Icons.schedule),
  };

  static Widget _status(Json m) {
    final (label, tone, icon) = _state(m);
    return StatusPill(label, tone: tone, icon: icon);
  }
}
