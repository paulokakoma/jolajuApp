import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../app/app_dependencies.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../core/utils/phone_normalizer.dart';
import '../../data/models/whatsapp.dart';
import '../widgets/empty_state.dart';
import '../widgets/status_chip.dart';
import '../widgets/skeleton.dart';

class WhatsAppScreen extends StatefulWidget {
  const WhatsAppScreen({
    super.key,
    this.initialQuery = '',
    required this.onDataChanged,
  });

  final String initialQuery;
  final VoidCallback onDataChanged;

  @override
  State<WhatsAppScreen> createState() => _WhatsAppScreenState();
}

class _WhatsAppScreenState extends State<WhatsAppScreen> {
  late final TextEditingController _searchController;
  final _messageController = TextEditingController();
  List<Conversation> _conversations = const [];
  Conversation? _selected;
  List<WhatsAppMessage> _messages = const [];
  bool _internalNote = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.initialQuery);
    _loadConversations();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _loadConversations() async {
    // O ecrã pode ter sido recriado (dados alterados) antes de carregar.
    if (!mounted) return;
    setState(() => _loading = true);
    final repo = context.read<AppDependencies>().whatsapp;
    final items = await repo.conversations(query: _searchController.text);
    Conversation? selected = _selected;
    if (selected != null) {
      selected = items.cast<Conversation?>().firstWhere(
        (c) => c?.id == selected!.id,
        orElse: () => items.isEmpty ? null : items.first,
      );
    } else if (items.isNotEmpty) {
      selected = items.first;
    }
    final messages = selected == null
        ? const <WhatsAppMessage>[]
        : await repo.messages(selected.id);
    if (!mounted) return;
    setState(() {
      _conversations = items;
      _selected = selected;
      _messages = messages;
      _loading = false;
    });
  }

  Future<void> _selectConversation(Conversation conversation) async {
    final repo = context.read<AppDependencies>().whatsapp;
    if (conversation.unreadCount > 0) {
      await repo.markRead(conversation.id);
    }
    final messages = await repo.messages(conversation.id);
    final refreshed = await repo.conversations(query: _searchController.text);
    if (!mounted) return;
    setState(() {
      _conversations = refreshed;
      _selected = refreshed.firstWhere(
        (c) => c.id == conversation.id,
        orElse: () => conversation,
      );
      _messages = messages;
    });
  }

  Future<void> _sendMessage() async {
    final selected = _selected;
    final text = _messageController.text.trim();
    if (selected == null || text.isEmpty) return;

    final deps = context.read<AppDependencies>();
    await deps.whatsapp.queueMessage(
      conversation: selected,
      body: text,
      internalNote: _internalNote,
    );
    _messageController.clear();
    widget.onDataChanged();
    await deps.sync.refreshCounts();
    await _selectConversation(selected);
  }

  Future<void> _createLocalConversation() async {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        // Em janelas baixas o formulário faz scroll em vez de transbordar.
        scrollable: true,
        title: const Text('Nova conversa WhatsApp'),
        content: SizedBox(
          width: JolajuSizes.dialogSm,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Nome do contacto *',
                ),
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextField(
                controller: phoneCtrl,
                decoration: const InputDecoration(
                  labelText: 'Telemóvel (+244) *',
                  hintText: '923 456 789',
                ),
              ),
            ],
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Abrir conversa'),
          ),
        ],
      ),
    );
    final name = nameCtrl.text.trim();
    final rawPhone = phoneCtrl.text.trim();
    nameCtrl.dispose();
    phoneCtrl.dispose();

    if (ok != true || name.isEmpty || rawPhone.isEmpty || !mounted) return;
    final phone = PhoneNormalizer.tryNormalize(rawPhone) ?? rawPhone;
    final now = DateTime.now().toUtc().toIso8601String();
    final id = const Uuid().v4();
    await context.read<AppDependencies>().database.db.insert('conversations', {
      'id': id,
      'contact_name': name,
      'phone': phone,
      'status': ConversationStatus.aberta.code,
      'last_message': null,
      'last_message_at': now,
      'unread_count': 0,
      'assigned_to': null,
      'client_id': null,
      'updated_at': now,
    });
    await _loadConversations();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final scheme = theme.colorScheme;

    if (_loading) {
      return const TableSkeleton(rows: 10, columns: 2);
    }

    // Janelas estreitas: lista mais estreita e sem o painel de contexto,
    // para a conversa manter uma largura legível.
    final wide = MediaQuery.sizeOf(context).width >= 1280;

    return Padding(
      padding: const EdgeInsets.all(JolajuSpacing.x6),
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: JolajuRadius.allLg,
          border: Border.all(color: tokens.borderSubtle),
        ),
        child: Row(
          children: [
            // Painel esquerdo: lista de conversas
            SizedBox(
              width: wide ? 300 : 260,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(JolajuSpacing.x3),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: (_) => _loadConversations(),
                            decoration: const InputDecoration(
                              hintText: 'Pesquisar conversa...',
                              prefixIcon: Icon(Icons.search_rounded, size: 18),
                            ),
                          ),
                        ),
                        const SizedBox(width: JolajuSpacing.x2),
                        IconButton(
                          tooltip: 'Nova conversa',
                          onPressed: _createLocalConversation,
                          icon: const Icon(Icons.add_comment_outlined),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: tokens.borderSubtle),
                  Expanded(
                    child: _conversations.isEmpty
                        ? EmptyState(
                            icon: Icons.chat_outlined,
                            title: 'Sem conversas',
                            message: 'As conversas sincronizadas ou iniciadas manualmente aparecem aqui.',
                            actionLabel: 'Nova conversa',
                            onAction: _createLocalConversation,
                          )
                        : ListView.separated(
                            itemCount: _conversations.length,
                            separatorBuilder: (_, _) =>
                                Divider(height: 1, color: tokens.borderSubtle),
                            itemBuilder: (context, index) {
                              final c = _conversations[index];
                              final selected = _selected?.id == c.id;
                              // Material próprio: o fundo do painel escondia o realce.
                              return Material(
                                type: MaterialType.transparency,
                                child: ListTile(
                                  selected: selected,
                                  onTap: () => _selectConversation(c),
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          c.contactName,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (c.unreadCount > 0)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: scheme.primary,
                                            borderRadius: JolajuRadius.allPill,
                                          ),
                                          child: Text(
                                            '${c.unreadCount}',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(color: Colors.white),
                                          ),
                                        ),
                                    ],
                                  ),
                                  subtitle: Text(
                                    c.lastMessage ?? c.phone,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            VerticalDivider(width: 1, color: tokens.borderSubtle),

            // Painel central: mensagens
            Expanded(
              child: _selected == null
                  ? const EmptyState(
                      icon: Icons.forum_outlined,
                      title: 'Selecione uma conversa',
                      message: 'Escolha uma conversa à esquerda para ver mensagens e notas internas.',
                    )
                  : Column(
                      children: [
                        Container(
                          height: 60,
                          padding: const EdgeInsets.symmetric(
                            horizontal: JolajuSpacing.x5,
                          ),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: tokens.borderSubtle),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _selected!.contactName,
                                      style: theme.textTheme.titleSmall,
                                    ),
                                    Text(
                                      _selected!.phone,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              StatusChip(
                                label: _selected!.status.label,
                                tone: SemanticTone.primary,
                                icon: Icons.chat_bubble_outline,
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Container(
                            color: tokens.canvas,
                            padding: const EdgeInsets.all(JolajuSpacing.x5),
                            child: _messages.isEmpty
                                ? const Center(
                                    child: Text(
                                      'Sem mensagens nesta conversa. As respostas enviadas ficam na fila local até ativação do conector WhatsApp.',
                                    ),
                                  )
                                : ListView.builder(
                                    itemCount: _messages.length,
                                    itemBuilder: (context, index) {
                                      final m = _messages[index];
                                      final outgoing =
                                          m.direction ==
                                          MessageDirection.outgoing;
                                      return Align(
                                        alignment: m.isInternalNote
                                            ? Alignment.center
                                            : outgoing
                                            ? Alignment.centerRight
                                            : Alignment.centerLeft,
                                        child: Container(
                                          margin: const EdgeInsets.only(
                                            bottom: JolajuSpacing.x3,
                                          ),
                                          padding: const EdgeInsets.all(
                                            JolajuSpacing.x3,
                                          ),
                                          constraints: const BoxConstraints(
                                            maxWidth: 480,
                                          ),
                                          decoration: BoxDecoration(
                                            color: m.isInternalNote
                                                ? tokens.warningContainer
                                                : outgoing
                                                ? scheme.primaryContainer
                                                : scheme.surface,
                                            borderRadius: JolajuRadius.allMd,
                                            border: Border.all(
                                              color: tokens.borderSubtle,
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              if (m.isInternalNote)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        bottom: 4,
                                                      ),
                                                  child: Text(
                                                    'Nota interna',
                                                    style: theme
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                          color: tokens
                                                              .onWarningContainer,
                                                        ),
                                                  ),
                                                ),
                                              Text(m.body),
                                              const SizedBox(height: 4),
                                              Text(
                                                '${Formats.time(m.sentAt)} · ${m.status.label}',
                                                style:
                                                    theme.textTheme.bodySmall,
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ),
                        Divider(height: 1, color: tokens.borderSubtle),
                        Padding(
                          padding: const EdgeInsets.all(JolajuSpacing.x4),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  FilterChip(
                                    label: const Text('Nota interna'),
                                    selected: _internalNote,
                                    onSelected: (v) =>
                                        setState(() => _internalNote = v),
                                  ),
                                  const SizedBox(width: JolajuSpacing.x3),
                                  Text(
                                    _internalNote
                                        ? 'Visível apenas para a equipa.'
                                        : 'Será colocada na fila local para envio via WhatsApp.',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                              const SizedBox(height: JolajuSpacing.x2),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _messageController,
                                      onSubmitted: (_) => _sendMessage(),
                                      decoration: InputDecoration(
                                        hintText: _internalNote
                                            ? 'Escrever nota interna...'
                                            : 'Escrever mensagem...',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: JolajuSpacing.x3),
                                  FilledButton.icon(
                                    onPressed: _sendMessage,
                                    icon: const Icon(
                                      Icons.send_rounded,
                                      size: 18,
                                    ),
                                    label: Text(
                                      _internalNote ? 'Guardar nota' : 'Enviar',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),

            // Painel direito: contexto da conversa
            if (_selected != null && wide) ...[
              VerticalDivider(width: 1, color: tokens.borderSubtle),
              SizedBox(
                width: 260,
                child: Padding(
                  padding: const EdgeInsets.all(JolajuSpacing.x4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Estado da conversa',
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: JolajuSpacing.x3),
                      DropdownButtonFormField<ConversationStatus>(
                        initialValue: _selected!.status,
                        items: [
                          for (final s in ConversationStatus.values)
                            DropdownMenuItem(value: s, child: Text(s.label)),
                        ],
                        onChanged: (next) async {
                          if (next == null) return;
                          await context
                              .read<AppDependencies>()
                              .whatsapp
                              .updateStatus(_selected!, next);
                          await _loadConversations();
                        },
                      ),
                      const SizedBox(height: JolajuSpacing.x5),
                      Text('Contacto', style: theme.textTheme.titleSmall),
                      const SizedBox(height: JolajuSpacing.x2),
                      Text(_selected!.contactName),
                      const SizedBox(height: JolajuSpacing.x1),
                      Text(_selected!.phone, style: theme.textTheme.bodySmall),
                      const SizedBox(height: JolajuSpacing.x2),
                      Text(
                        'Última atividade: ${Formats.relative(_selected!.lastMessageAt)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
