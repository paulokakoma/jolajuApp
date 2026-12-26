import 'dart:async';

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../app/app_dependencies.dart';
import '../../core/api/api_error.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/jolaju_theme.dart';
import '../../core/utils/formats.dart';
import '../../data/repositories/quick_sale.dart';
import '../../data/sync/sync_service.dart';
import '../widgets/item_details.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/jolaju_snackbar.dart';
import '../widgets/section_card.dart';
import '../widgets/status_chip.dart';
import '../widgets/skeleton.dart';
import 'plans_settings.dart';

/// Configurações do sistema, geridas por um único gestor: a conta, os
/// produtos e preços, as categorias financeiras, a aparência e os dados
/// locais (cópias de segurança).
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.onDataChanged});

  final VoidCallback onDataChanged;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(JolajuSpacing.x8),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: JolajuSizes.formTwoColumnMax,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _AccountCard(),
              const SizedBox(height: JolajuSpacing.x5),
              const _ProductsCard(),
              const SizedBox(height: JolajuSpacing.x5),
              const PlansCard(),
              const SizedBox(height: JolajuSpacing.x5),
              _CategoriesCard(onDataChanged: widget.onDataChanged),
              const SizedBox(height: JolajuSpacing.x5),
              const _AppearanceCard(),
              const SizedBox(height: JolajuSpacing.x5),
              _DataCard(onDataChanged: widget.onDataChanged),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================== Conta

class _AccountCard extends StatefulWidget {
  const _AccountCard();

  @override
  State<_AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<_AccountCard> {
  late final TextEditingController _name;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(
      text: context.read<AuthController>().displayName,
    );
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    setState(() => _saving = true);
    final error = await context.read<AuthController>().changeName(_name.text);
    if (!mounted) return;
    setState(() => _saving = false);
    showJolajuSnack(
      context,
      error ?? 'Nome atualizado.',
      icon: error == null
          ? Icons.check_circle_outline_rounded
          : Icons.error_outline_rounded,
    );
  }

  Future<void> _changePassword() async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _PasswordDialog(),
    );
    if (result == null || !mounted) return;
    final error = await context.read<AuthController>().changePassword(
      currentPassword: result.$1,
      newPassword: result.$2,
    );
    if (!mounted) return;
    showJolajuSnack(
      context,
      error ?? 'Palavra-passe alterada.',
      icon: error == null
          ? Icons.check_circle_outline_rounded
          : Icons.error_outline_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final auth = context.watch<AuthController>();
    final username = auth.user?.username ?? '—';

    return SectionCard(
      title: 'Conta do gestor',
      subtitle: 'Entra com "$username" na app de gestão',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Nome'),
                ),
              ),
              const SizedBox(width: JolajuSpacing.x3),
              FilledButton(
                onPressed: _saving ? null : _saveName,
                child: Text(_saving ? 'A guardar…' : 'Guardar nome'),
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x4),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Nome de acesso: $username',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _changePassword,
                icon: const Icon(Icons.lock_reset_rounded, size: 18),
                label: const Text('Mudar palavra-passe'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Muda a palavra-passe do gestor (pede a atual). Usado também no ecrã Equipa.
Future<void> changeManagerPassword(BuildContext context) async {
  final result = await showDialog<(String, String)>(
    context: context,
    builder: (_) => const _PasswordDialog(),
  );
  if (result == null || !context.mounted) return;
  final error = await context.read<AuthController>().changePassword(
    currentPassword: result.$1,
    newPassword: result.$2,
  );
  if (!context.mounted) return;
  showJolajuSnack(
    context,
    error ?? 'Palavra-passe alterada.',
    icon: error == null
        ? Icons.check_circle_outline_rounded
        : Icons.error_outline_rounded,
  );
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Mudar palavra-passe'),
      content: SizedBox(
        width: JolajuSizes.dialogSm,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _current,
                obscureText: true,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Palavra-passe atual',
                ),
                validator: (v) =>
                    (v ?? '').isEmpty ? 'Indique a palavra-passe atual.' : null,
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextFormField(
                controller: _next,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Nova palavra-passe',
                ),
                validator: (v) =>
                    (v ?? '').length < 6 ? 'Mínimo 6 caracteres.' : null,
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextFormField(
                controller: _repeat,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Repetir nova palavra-passe',
                ),
                validator: (v) =>
                    v != _next.text ? 'As palavras-passe não coincidem.' : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              Navigator.of(context).pop((_current.text, _next.text));
            }
          },
          child: const Text('Mudar palavra-passe'),
        ),
      ],
    );
  }
}

// ==================================================== Produtos e preços

class _ProductsCard extends StatefulWidget {
  const _ProductsCard();

  @override
  State<_ProductsCard> createState() => _ProductsCardState();
}

class _ProductsCardState extends State<_ProductsCard> {
  static String? _openedProduct;
  List<Map<String, dynamic>> _products = const [];
  bool _online = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final deps = context.read<AppDependencies>();
    // Offline-first: a lista guardada neste computador aparece já.
    final products = _withQuick(await deps.settings.cachedProducts());
    if (!mounted) return;
    setState(() {
      _products = products;
      _online = true;
      _loading = false;
    });
    unawaited(_refreshProducts(deps));
  }

  /// Junta os produtos da venda rápida que ainda não
  /// existam, com os preços iniciais, para a gestão os poder editar.
  static List<Map<String, dynamic>> _withQuick(
    List<Map<String, dynamic>> products,
  ) => [
    ...products,
    for (final q in QuickProduct.all)
      if (!products.any((p) => p['id']?.toString() == q.id))
        {
          'id': q.id,
          'name': 'Água ${q.label} (venda rápida)',
          'sizeLabel': q.label,
          'unitPrice': q.defaultPrice,
          'active': true,
        },
  ];

  /// Em segundo plano: atualiza a lista com o servidor (se houver ligação
  /// e nada por enviar daqui).
  Future<void> _refreshProducts(AppDependencies deps) async {
    if (!deps.api.hasSession || deps.sync.pendingCount > 0) return;
    try {
      final remote = await deps.api.listProducts();
      await deps.settings.cacheProducts(remote);
      if (mounted) setState(() => _products = _withQuick(remote));
    } on ApiException {
      // Sem ligação: fica a lista guardada.
    }
  }

  Future<void> _edit([Map<String, dynamic>? product]) async {
    final result = await showDialog<_ProductForm>(
      context: context,
      builder: (_) => _ProductDialog(product: product),
    );
    if (result == null || !mounted) return;
    final deps = context.read<AppDependencies>();
    try {
      // Grava neste computador e segue para o servidor pela fila.
      final id = product?['id']?.toString() ?? const Uuid().v4();
      final saved = <String, dynamic>{
        ...?product,
        'id': id,
        'name': result.name,
        'sizeLabel': result.size,
        'unitPrice': result.price,
        'active': result.active,
      };
      await deps.settings.cacheProducts([
        for (final p in _products)
          if (p['id']?.toString() != id) p,
        saved,
      ]);
      await deps.database.db.transaction((txn) async {
        await deps.outbox.enqueue(
          txn,
          eventType: 'PRODUCT_SAVED',
          aggregateType: 'PRODUCT',
          aggregateId: id,
          payload: {
            'product_id': id,
            'name': result.name,
            'size_label': result.size,
            'unit_price': result.price,
            'active': result.active,
          },
        );
      });
      unawaited(deps.sync.refreshCounts());
      await _load();
      if (!mounted) return;
      showJolajuSnack(context, 'Produto ${result.name} guardado.');
    } on ApiException catch (e) {
      if (!mounted) return;
      showJolajuSnack(context, e.message, icon: Icons.error_outline_rounded);
    }
  }

  Future<void> _delete(Map<String, dynamic> product) async {
    final name = product['name']?.toString() ?? '';
    final ok = await showConfirmDialog(
      context,
      title: 'Apagar o produto $name?',
      message: 'Deixa de aparecer nas listas. As vendas já feitas ficam.',
      confirmLabel: 'Apagar produto',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final deps = context.read<AppDependencies>();
    final id = product['id'].toString();
    await deps.settings.cacheProducts([
      for (final p in _products)
        if (p['id']?.toString() != id &&
            !QuickProduct.all.any((q) => q.id == p['id']?.toString()))
          p,
    ]);
    await deps.database.db.transaction((txn) async {
      await deps.outbox.enqueue(
        txn,
        eventType: 'PRODUCT_DELETED',
        aggregateType: 'PRODUCT',
        aggregateId: id,
        payload: {'product_id': id},
      );
    });
    unawaited(deps.sync.refreshCounts());
    await _load();
    if (!mounted) return;
    showJolajuSnack(context, 'Produto $name apagado.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);

    final opened = _products
        .where((p) => '${p['id']}' == _openedProduct)
        .firstOrNull;
    if (opened != null) {
      void back() => setState(() => _openedProduct = null);
      // Os produtos da venda rápida são fixos: só se alteram.
      final fixed = QuickProduct.all.any(
        (q) => q.id == opened['id']?.toString(),
      );
      return ItemDetails(
        inline: true,
        backLabel: 'Produtos e preços',
        onBack: back,
        title: opened['name']?.toString() ?? '',
        subtitle: opened['sizeLabel']?.toString() ?? '',
        status: StatusChip(
          label: opened['active'] != false ? 'Ativo' : 'Inativo',
          tone: opened['active'] != false
              ? SemanticTone.success
              : SemanticTone.neutral,
        ),
        actions: [
          ItemAction(
            label: 'Editar',
            icon: Icons.edit_outlined,
            onPressed: _online ? () => _edit(opened) : null,
          ),
          ItemAction(
            label: 'Apagar',
            icon: Icons.delete_outline_rounded,
            destructive: true,
            onPressed: fixed
                ? null
                : () async {
                    await _delete(opened);
                    if (mounted &&
                        !_products.any((p) => p['id'] == opened['id'])) {
                      back();
                    }
                  },
          ),
        ],
        fields: [
          (
            'Preço',
            Formats.money((opened['unitPrice'] as num?)?.toDouble() ?? 0),
          ),
          ('Tamanho', opened['sizeLabel']?.toString() ?? ''),
          if (fixed) ('Venda rápida', 'Sim (não se pode apagar)'),
        ],
      );
    }
    return SectionCard(
      title: 'Produtos e preços',
      subtitle:
          'O preço do primeiro produto ativo é usado nas encomendas novas',
      trailing: FilledButton.icon(
        onPressed: _online ? () => _edit() : null,
        icon: const Icon(Icons.add_rounded, size: 18),
        label: const Text('Novo produto'),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: JolajuSpacing.x5,
        vertical: JolajuSpacing.x2,
      ),
      child: _loading
          ? const Padding(
              padding: EdgeInsets.all(JolajuSpacing.x5),
              child: TableSkeleton(rows: 2, columns: 3),
            )
          : _products.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x4),
              child: Text(
                'Ainda não há produtos. Enquanto não houver, o garrafão custa '
                '${Formats.money(1500)}.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: tokens.textMuted,
                ),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < _products.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: tokens.borderSubtle),
                  _ProductRow(
                    product: _products[i],
                    onOpen: () => setState(
                      () => _openedProduct = '${_products[i]['id']}',
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({required this.product, required this.onOpen});

  final Map<String, dynamic> product;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final active = product['active'] != false;
    final size = product['sizeLabel']?.toString();
    final price = (product['unitPrice'] as num?)?.toDouble() ?? 0;
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x3),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product['name']?.toString() ?? '',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: tokens.textStrong,
                    ),
                  ),
                  if (size != null && size.isNotEmpty)
                    Text(
                      size,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: tokens.textMuted,
                      ),
                    ),
                ],
              ),
            ),
            StatusChip(
              label: active ? 'Ativo' : 'Inativo',
              tone: active ? SemanticTone.success : SemanticTone.neutral,
            ),
            const SizedBox(width: JolajuSpacing.x4),
            SizedBox(
              width: 140,
              child: Text(
                Formats.money(price),
                textAlign: TextAlign.right,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: tokens.textStrong,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductForm {
  const _ProductForm(this.name, this.size, this.price, this.active);

  final String name;
  final String? size;
  final double price;
  final bool active;
}

class _ProductDialog extends StatefulWidget {
  const _ProductDialog({this.product});

  final Map<String, dynamic>? product;

  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.product?['name']?.toString() ?? 'Garrafão de água',
  );
  late final _size = TextEditingController(
    text: widget.product?['sizeLabel']?.toString() ?? '20 L',
  );
  late final _price = TextEditingController(
    text: ((widget.product?['unitPrice'] as num?)?.toDouble() ?? 1500)
        .toStringAsFixed(0),
  );
  late bool _active = widget.product?['active'] != false;

  @override
  void dispose() {
    _name.dispose();
    _size.dispose();
    _price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.product == null ? 'Novo produto' : 'Editar produto'),
      content: SizedBox(
        width: JolajuSizes.dialogSm,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Nome'),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Indique o nome.' : null,
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextFormField(
                controller: _size,
                decoration: const InputDecoration(
                  labelText: 'Tamanho (opcional)',
                ),
              ),
              const SizedBox(height: JolajuSpacing.x3),
              TextFormField(
                controller: _price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Preço',
                  suffixText: 'AOA',
                ),
                validator: (v) => Formats.parseAmount(v ?? '') <= 0
                    ? 'Indique um preço maior que zero.'
                    : null,
              ),
              const SizedBox(height: JolajuSpacing.x2),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Ativo'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            Navigator.of(context).pop(
              _ProductForm(
                _name.text.trim(),
                _size.text.trim().isEmpty ? null : _size.text.trim(),
                Formats.parseAmount(_price.text),
                _active,
              ),
            );
          },
          child: const Text('Guardar produto'),
        ),
      ],
    );
  }
}

// ================================================ Categorias financeiras

class _CategoriesCard extends StatefulWidget {
  const _CategoriesCard({required this.onDataChanged});

  final VoidCallback onDataChanged;

  @override
  State<_CategoriesCard> createState() => _CategoriesCardState();
}

class _CategoriesCardState extends State<_CategoriesCard> {
  static String? _openedCategory;
  List<Map<String, Object?>> _categories = const [];
  bool _online = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final deps = context.read<AppDependencies>();
    // Offline-first: as categorias guardadas aparecem já; o servidor só
    // atualiza em segundo plano.
    const online = true;
    unawaited(_refreshCategories(deps));
    final rows = await deps.database.db.query(
      'finance_categories',
      orderBy: 'name COLLATE NOCASE',
    );
    if (!mounted) return;
    setState(() {
      _categories = rows;
      _online = online;
    });
  }

  Future<void> _refreshCategories(AppDependencies deps) async {
    if (!deps.api.hasSession || deps.sync.pendingCount > 0) return;
    try {
      await _storeLocally(await deps.api.listFinanceCategories());
    } on ApiException {
      return;
    }
    final rows = await deps.database.db.query(
      'finance_categories',
      orderBy: 'name COLLATE NOCASE',
    );
    if (mounted) setState(() => _categories = rows);
  }

  Future<void> _storeLocally(List<Map<String, dynamic>> items) async {
    final db = context.read<AppDependencies>().database.db;
    final batch = db.batch();
    for (final c in items) {
      batch.insert('finance_categories', {
        'id': c['id'].toString(),
        'name': c['name']?.toString() ?? '',
        'movement_type': c['type']?.toString(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<void> _edit({Map<String, Object?>? category, String? type}) async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _CategoryDialog(
        name: category?['name'] as String?,
        type: (category?['movement_type'] as String?) ?? type ?? 'SAIDA',
      ),
    );
    if (result == null || !mounted) return;
    try {
      final deps = context.read<AppDependencies>();
      final id = (category?['id'] as String?) ?? const Uuid().v4();
      // Grava neste computador e segue para o servidor pela fila.
      await deps.database.db.transaction((txn) async {
        await txn.insert('finance_categories', {
          'id': id,
          'name': result.$1,
          'movement_type': result.$2,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await deps.outbox.enqueue(
          txn,
          eventType: 'FINANCE_CATEGORY_SAVED',
          aggregateType: 'FINANCE_CATEGORY',
          aggregateId: id,
          payload: {'category_id': id, 'name': result.$1, 'type': result.$2},
        );
      });
      unawaited(deps.sync.refreshCounts());
      widget.onDataChanged();
      await _load();
      if (!mounted) return;
      showJolajuSnack(context, 'Categoria ${result.$1} guardada.');
    } on ApiException catch (e) {
      if (!mounted) return;
      showJolajuSnack(context, e.message, icon: Icons.error_outline_rounded);
    }
  }

  Future<void> _delete(Map<String, Object?> category) async {
    final name = category['name'] as String? ?? '';
    final ok = await showConfirmDialog(
      context,
      title: 'Apagar a categoria $name?',
      message:
          'Deixa de aparecer nas listas. Os movimentos já registados com '
          'ela ficam como estão.',
      confirmLabel: 'Apagar categoria',
      destructive: true,
    );
    if (!ok || !mounted) return;
    final deps = context.read<AppDependencies>();
    final id = category['id'] as String;
    await deps.database.db.transaction((txn) async {
      await txn.delete('finance_categories', where: 'id = ?', whereArgs: [id]);
      await deps.outbox.enqueue(
        txn,
        eventType: 'FINANCE_CATEGORY_DELETED',
        aggregateType: 'FINANCE_CATEGORY',
        aggregateId: id,
        payload: {'category_id': id},
      );
    });
    unawaited(deps.sync.refreshCounts());
    widget.onDataChanged();
    await _load();
    if (!mounted) return;
    showJolajuSnack(context, 'Categoria $name apagada.');
  }

  @override
  Widget build(BuildContext context) {
    Widget column(String title, String type) {
      final items = _categories
          .where((c) => c['movement_type'] == type)
          .toList();
      return _CategoryColumn(
        title: title,
        items: items,
        onAdd: _online ? () => _edit(type: type) : null,
        onOpen: (c) => setState(() => _openedCategory = '${c['id']}'),
      );
    }

    final opened = _categories
        .where((c) => '${c['id']}' == _openedCategory)
        .firstOrNull;
    if (opened != null) {
      void back() => setState(() => _openedCategory = null);
      final entrada = opened['movement_type'] == 'ENTRADA';
      return ItemDetails(
        inline: true,
        backLabel: 'Categorias financeiras',
        onBack: back,
        title: opened['name'] as String? ?? '',
        subtitle: entrada ? 'Categoria de entradas' : 'Categoria de saídas',
        actions: [
          ItemAction(
            label: 'Editar',
            icon: Icons.edit_outlined,
            onPressed: _online ? () => _edit(category: opened) : null,
          ),
          ItemAction(
            label: 'Apagar',
            icon: Icons.delete_outline_rounded,
            destructive: true,
            onPressed: () async {
              await _delete(opened);
              if (mounted && !_categories.any((c) => c['id'] == opened['id'])) {
                back();
              }
            },
          ),
        ],
        fields: [('Tipo', entrada ? 'Entrada' : 'Saída')],
      );
    }
    return SectionCard(
      title: 'Categorias financeiras',
      subtitle: 'Usadas para classificar as entradas e as saídas',
      child: LayoutBuilder(
        builder: (context, box) {
          final entradas = column('Entradas', 'ENTRADA');
          final saidas = column('Saídas', 'SAIDA');
          if (box.maxWidth < 560) {
            return Column(
              children: [
                entradas,
                const SizedBox(height: JolajuSpacing.x5),
                saidas,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: entradas),
              const SizedBox(width: JolajuSpacing.x5),
              Expanded(child: saidas),
            ],
          );
        },
      ),
    );
  }
}

class _CategoryColumn extends StatelessWidget {
  const _CategoryColumn({
    required this.title,
    required this.items,
    required this.onAdd,
    required this.onOpen,
  });

  final String title;
  final List<Map<String, Object?>> items;
  final VoidCallback? onAdd;
  final ValueChanged<Map<String, Object?>> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: tokens.textStrong,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Nova'),
            ),
          ],
        ),
        Divider(height: 1, color: tokens.borderSubtle),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x3),
            child: Text(
              'Sem categorias.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: tokens.textMuted,
              ),
            ),
          )
        else
          for (final c in items)
            InkWell(
              onTap: () => onOpen(c),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        c['name'] as String? ?? '',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: tokens.textBody,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({required this.name, required this.type});

  final String? name;
  final String type;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.name ?? '');
  late String _type = widget.type;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.name == null ? 'Nova categoria' : 'Editar categoria'),
      content: SizedBox(
        width: JolajuSizes.dialogSm,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Nome'),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Indique o nome.' : null,
              ),
              const SizedBox(height: JolajuSpacing.x4),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'ENTRADA', label: Text('Entrada')),
                  ButtonSegment(value: 'SAIDA', label: Text('Saída')),
                ],
                selected: {_type},
                onSelectionChanged: (s) => setState(() => _type = s.first),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              Navigator.of(context).pop((_name.text.trim(), _type));
            }
          },
          child: const Text('Guardar categoria'),
        ),
      ],
    );
  }
}

// ============================================================ Aparência

class _AppearanceCard extends StatelessWidget {
  const _AppearanceCard();

  @override
  Widget build(BuildContext context) {
    final themeMode = context.watch<ThemeModeController>();
    return SectionCard(
      title: 'Aparência',
      subtitle: 'Tema da interface',
      child: Align(
        alignment: Alignment.centerLeft,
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
          onSelectionChanged: (selection) => themeMode.setMode(selection.first),
        ),
      ),
    );
  }
}

// ================================================ Dados e cópia de segurança

class _DataCard extends StatefulWidget {
  const _DataCard({required this.onDataChanged});

  final VoidCallback onDataChanged;

  @override
  State<_DataCard> createState() => _DataCardState();
}

class _DataCardState extends State<_DataCard> {
  static String? _openedBackup;
  List<File> _backups = const [];
  DateTime? _lastSync;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final deps = context.read<AppDependencies>();
    final backups = await deps.database.listBackups();
    final last = await deps.outbox.getState(SyncService.lastSyncKey);
    if (!mounted) return;
    setState(() {
      _backups = backups;
      _lastSync = last == null ? null : DateTime.tryParse(last);
    });
  }

  Future<void> _backup() async {
    setState(() => _busy = true);
    try {
      final file = await context
          .read<AppDependencies>()
          .database
          .createBackup();
      await _load();
      if (!mounted) return;
      showJolajuSnack(context, 'Cópia criada: ${_fileName(file)}.');
    } catch (e) {
      if (!mounted) return;
      showJolajuSnack(
        context,
        'Não foi possível criar a cópia: $e',
        icon: Icons.error_outline_rounded,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore(File backup) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Restaurar a cópia de ${_label(backup)}?',
      message:
          'A base atual é substituída por esta cópia quando a app voltar a '
          'abrir. A base atual fica guardada ao lado, por segurança. A app '
          'fecha agora.',
      confirmLabel: 'Restaurar e fechar',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await context.read<AppDependencies>().database.scheduleRestore(backup);
    exit(0);
  }

  Future<void> _clearLocalData() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Limpar a base local?',
      message:
          'Remove os registos e a fila de sincronização deste computador. Os '
          'dados já sincronizados continuam no servidor e voltam na próxima '
          'sincronização.',
      confirmLabel: 'Limpar base local',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    final deps = context.read<AppDependencies>();
    await deps.database.clearOperationalData();
    await deps.sync.refreshCounts();
    widget.onDataChanged();
    if (!mounted) return;
    showJolajuSnack(context, 'Base local limpa neste computador.');
  }

  static String _fileName(File f) => f.uri.pathSegments.last;

  /// `jolaju-20261211-103000.db` → `11/12/2026 10:30`.
  static String _label(File f) {
    final m = RegExp(r'(\d{4})(\d{2})(\d{2})-(\d{2})(\d{2})')
        .firstMatch(_fileName(f));
    if (m == null) return _fileName(f);
    return '${m[3]}/${m[2]}/${m[1]} ${m[4]}:${m[5]}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = JolajuTokens.of(context);
    final sync = context.watch<SyncController>();
    final muted = theme.textTheme.bodyMedium?.copyWith(color: tokens.textMuted);
    final opened = _backups.where((b) => b.path == _openedBackup).firstOrNull;
    if (opened != null) {
      return ItemDetails(
        inline: true,
        backLabel: 'Dados e cópias de segurança',
        onBack: () => setState(() => _openedBackup = null),
        title: 'Cópia de segurança',
        subtitle: _label(opened),
        actions: [
          ItemAction(
            label: 'Restaurar esta cópia',
            icon: Icons.settings_backup_restore_rounded,
            primary: true,
            onPressed: _busy ? null : () => _restore(opened),
          ),
        ],
        fields: [
          ('Criada', _label(opened)),
          (
            'Tamanho',
            '${(opened.lengthSync() / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB',
          ),
        ],
      );
    }

    return SectionCard(
      title: 'Dados e cópia de segurança',
      subtitle: 'Base local deste computador',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _lastSync == null
                ? 'Ainda não sincronizou com o servidor.'
                : 'Última sincronização: ${Formats.dateTime(_lastSync)}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: tokens.textStrong,
            ),
          ),
          const SizedBox(height: JolajuSpacing.x1),
          Text(
            sync.pendingCount == 0
                ? 'Sem registos por enviar.'
                : '${sync.pendingCount} registo(s) por enviar ao servidor.',
            style: muted,
          ),
          const SizedBox(height: JolajuSpacing.x4),
          Wrap(
            spacing: JolajuSpacing.x3,
            runSpacing: JolajuSpacing.x2,
            children: [
              FilledButton.icon(
                onPressed: _busy ? null : _backup,
                icon: const Icon(Icons.save_alt_rounded, size: 18),
                label: Text(_busy ? 'A criar cópia…' : 'Criar cópia agora'),
              ),
              OutlinedButton.icon(
                onPressed: _clearLocalData,
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                label: const Text('Limpar base local'),
              ),
            ],
          ),
          const SizedBox(height: JolajuSpacing.x5),
          Text(
            'Cópias guardadas',
            style: theme.textTheme.labelLarge?.copyWith(
              color: tokens.textStrong,
            ),
          ),
          const SizedBox(height: JolajuSpacing.x2),
          Divider(height: 1, color: tokens.borderSubtle),
          if (_backups.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: JolajuSpacing.x3),
              child: Text('Ainda não há cópias.', style: muted),
            )
          else
            for (final b in _backups.take(10)) ...[
              InkWell(
                onTap: () => setState(() => _openedBackup = b.path),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: JolajuSpacing.x2,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 18,
                        color: tokens.textMuted,
                      ),
                      const SizedBox(width: JolajuSpacing.x3),
                      Expanded(
                        child: Text(
                          _label(b),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: tokens.textBody,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      Text(
                        '${(b.lengthSync() / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB',
                        style: muted,
                      ),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, color: tokens.borderSubtle),
            ],
          const SizedBox(height: JolajuSpacing.x4),
          Text(
            '${AppConfig.appName} v${AppConfig.appVersion} · fuso ${AppConfig.timezone}',
            style: theme.textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          ),
        ],
      ),
    );
  }
}
