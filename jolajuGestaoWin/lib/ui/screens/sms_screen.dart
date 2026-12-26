import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_dependencies.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/models/client.dart';
import '../../data/repositories/sms_repository.dart';
import '../widgets/section_card.dart';
import '../widgets/skeleton.dart';
import '../widgets/pager.dart';
import '../widgets/item_details.dart';
import '../widgets/empty_state.dart';
import '../widgets/jolaju_snackbar.dart';
import '../widgets/status_chip.dart';

/// Para quem vai o SMS.
enum _Target { client, phone, block, all }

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
  /// Mensagem aberta nos detalhes.
  static String? _opened;

  /// Um SMS tem até 160 caracteres (153 por parte quando é mais longo).
  static const _single = 160;
  static const _part = 153;

  final _text = TextEditingController();
  final _block = TextEditingController();
  final _phones = TextEditingController();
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
    for (final c in [_text, _block, _search, _phones]) {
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

  /// Números angolanos (9 algarismos a começar por 9) escritos à mão,
  /// separados por vírgula ou mudança de linha; repetidos contam uma vez.
  static List<String> _numbers(String raw) {
    final found = <String>{};
    for (final part in raw.split(RegExp(r'[,;\n]+'))) {
      var digits = part.replaceAll(RegExp(r'\D'), '');
      if (digits.startsWith('244') && digits.length == 12) {
        digits = digits.substring(3);
      }
      if (RegExp(r'^9\d{8}$').hasMatch(digits)) found.add(digits);
    }
    return found.toList();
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
      _Target.phone => [
        for (final n in _numbers(_phones.text)) SmsRecipient(phone: n),
      ],
      _Target.block => await deps.sms.clients(block: _block.text.trim()),
      _Target.all => await deps.sms.clients(),
    };
    if (!mounted) return;
    if (recipients.isEmpty) {
      showJolajuSnack(context, switch (_target) {
        _Target.client => 'Escolha o cliente.',
        _Target.phone =>
          'Escreva um número válido (9 algarismos a começar por 9).',
        _ => 'Não há clientes com telefone para este envio.',
      }, icon: Icons.info_outline);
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
      _phones.clear();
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
              ButtonSegment(value: _Target.client, label: Text('Cliente')),
              ButtonSegment(value: _Target.phone, label: Text('Número')),
              ButtonSegment(value: _Target.block, label: Text('Quadra')),
              ButtonSegment(value: _Target.all, label: Text('Todos')),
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
          ] else if (_target == _Target.phone)
            TextField(
              controller: _phones,
              keyboardType: TextInputType.phone,
              minLines: 1,
              maxLines: 3,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Números de telefone',
                hintText: '923 456 789, 912 345 678',
                prefixIcon: const Icon(Icons.dialpad_rounded),
                helperText: _phones.text.trim().isEmpty
                    ? 'Para quem não está na lista de clientes. Separe com vírgulas.'
                    : '${_numbers(_phones.text).length} número(s) válido(s)',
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

    final history = _history ?? const <SmsMessageRow>[];
    final muted = theme.textTheme.bodyMedium?.copyWith(color: tokens.textMuted);
    final list = SectionCard(
      title: 'Mensagens',
      subtitle: '${history.length} no total',
      padding: EdgeInsets.zero,
      child: _history == null
          ? const Padding(
              padding: EdgeInsets.all(JolajuSpacing.x6),
              child: TableSkeleton(columns: 4),
            )
          : history.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(JolajuSpacing.x6),
              child: EmptyState(
                icon: Icons.sms_outlined,
                title: 'Ainda sem mensagens',
                message: 'As mensagens que escrever aparecem aqui.',
              ),
            )
          : PagedTable(
              total: history.length,
              page: _page,
              onPage: (p) => setState(() => _page = p),
              table: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: box.maxWidth),
                    child: DataTable(
                      showCheckboxColumn: false,
                      headingRowHeight: 48,
                      dataRowMinHeight: 56,
                      dataRowMaxHeight: 56,
                      columns: const [
                        DataColumn(label: Text('PARA')),
                        DataColumn(label: Text('MENSAGEM')),
                        DataColumn(label: Text('QUANDO')),
                        DataColumn(label: Text('ESTADO')),
                      ],
                      rows: [
                        for (final m in pageOf(history, _page))
                          detailsRow(
                            onOpen: () => setState(() => _opened = m.id),
                            cells: [
                              DataCell(
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      m.clientName ?? m.phone,
                                      style: theme.textTheme.bodyLarge
                                          ?.copyWith(color: tokens.textStrong),
                                    ),
                                    if (m.clientName != null)
                                      Text(m.phone, style: muted),
                                  ],
                                ),
                              ),
                              DataCell(
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 320,
                                  ),
                                  child: Text(
                                    m.text,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              DataCell(
                                Text(
                                  Formats.dateTime(m.createdAt),
                                  style: muted,
                                ),
                              ),
                              DataCell(_statusChip(m)),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );

    final opened = history.where((m) => m.id == _opened).firstOrNull;
    if (opened != null) {
      return ItemDetails(
        backLabel: 'Mensagens',
        onBack: () => setState(() => _opened = null),
        title: opened.clientName ?? opened.phone,
        subtitle: opened.clientName == null
            ? 'Número fora da lista de clientes'
            : opened.phone,
        status: _statusChip(opened),
        actions: [
          ItemAction(
            label: 'Enviar outra vez',
            icon: Icons.send_rounded,
            primary: true,
            onPressed: () => _resend(opened),
          ),
        ],
        fields: [
          ('Mensagem', opened.text),
          ('Escrita em', Formats.dateTime(opened.createdAt)),
          (
            'Enviada em',
            opened.sentAt == null
                ? 'Ainda não'
                : Formats.dateTime(opened.sentAt),
          ),
          if (opened.error != null) ('Motivo', opened.error!),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 980;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(JolajuSpacing.x8),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 460, child: compose),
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

  /// Volta a pôr a mesma mensagem na fila, para o mesmo número.
  Future<void> _resend(SmsMessageRow m) async {
    final deps = context.read<AppDependencies>();
    await deps.sms.queue([
      SmsRecipient(
        phone: m.phone,
        clientId: m.clientId,
        clientName: m.clientName,
      ),
    ], m.text);
    unawaited(deps.sync.refreshCounts());
    widget.onDataChanged();
    await _load();
    if (!mounted) return;
    setState(() => _opened = null);
    showJolajuSnack(
      context,
      'SMS na fila. Segue ao sincronizar.',
      icon: Icons.sms_outlined,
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
    // Na fila com erro: o servidor tentou e a MIMO recusou.
    _ when m.error != null => Tooltip(
      message: m.error!,
      child: const StatusChip(
        label: 'Não enviada',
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
