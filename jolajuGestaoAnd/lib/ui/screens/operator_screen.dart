import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/app_services.dart';
import '../../core/auth/session_controller.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/phone_normalizer.dart';
import '../../data/models/finance.dart';
import '../../data/remote/gestao_api.dart';
import '../forms.dart';
import '../labels.dart';
import '../widgets/common.dart';

/// Secções do operador (vendas rápidas e cadastro porta-a-porta).
enum OperatorSection {
  sale('Venda rápida', Icons.point_of_sale_outlined, Icons.point_of_sale),
  deliveries(
    'Entregas do dia',
    Icons.local_shipping_outlined,
    Icons.local_shipping,
  ),
  newClient(
    'Novo cliente',
    Icons.person_add_alt_outlined,
    Icons.person_add_alt_1,
  ),
  clients('Clientes', Icons.groups_outlined, Icons.groups),
  today('Vendas de hoje', Icons.receipt_long_outlined, Icons.receipt_long);

  const OperatorSection(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Ecrã do operador (perfil OPERATOR), com menu lateral próprio. O conteúdo
/// de cada secção é construído a seguir.
class OperatorScreen extends StatefulWidget {
  const OperatorScreen({super.key});

  @override
  State<OperatorScreen> createState() => _OperatorScreenState();
}

class _OperatorScreenState extends State<OperatorScreen> {
  OperatorSection _section = OperatorSection.sale;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final name = session.user?.fullName ?? '';
    return Scaffold(
      appBar: AppBar(
        title: Text(_section.label),
        actions: const [SyncButton()],
      ),
      drawer: NavigationDrawer(
        selectedIndex: _section.index,
        onDestinationSelected: (i) {
          setState(() => _section = OperatorSection.values[i]);
          Navigator.pop(context);
        },
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 20, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'Operador' : name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text('Operador'),
              ],
            ),
          ),
          for (final s in OperatorSection.values)
            NavigationDrawerDestination(
              icon: Icon(s.icon),
              selectedIcon: Icon(s.selectedIcon),
              label: Text(s.label),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 28, vertical: 8),
            child: Divider(),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: ListTile(
              leading: const Icon(Icons.logout_rounded),
              title: const Text('Sair'),
              onTap: session.logout,
            ),
          ),
        ],
      ),
      body: switch (_section) {
        OperatorSection.sale => const _QuickSaleView(),
        OperatorSection.deliveries => const _TodayDeliveriesView(),
        OperatorSection.newClient => const _NewClientView(),
        OperatorSection.clients => const _ClientsView(),
        OperatorSection.today => const _TodaySalesView(),
      },
    );
  }
}

/// Venda rápida: cartões para 5 L, 6 L, 10 L e 20 L; um toque pede confirmação.
/// As vendas ficam no telemóvel e o total de hoje acumula.
class _QuickSaleView extends StatefulWidget {
  const _QuickSaleView();

  @override
  State<_QuickSaleView> createState() => _QuickSaleViewState();
}

class _QuickSaleViewState extends State<_QuickSaleView> {
  Map<String, double> _prices = const {};
  (double, int, Map<String, int>) _today = (0, 0, const {});

  GestaoApi get _api => context.read<AppServices>().api;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = _api;
    final prices = await api.quickPrices();
    final today = await api.quickSalesToday();
    if (!mounted) return;
    setState(() {
      _prices = prices;
      _today = today;
    });
  }

  Future<void> _sell(String id, String label, double fallback) async {
    final price = _prices[id] ?? fallback;
    final api = _api;
    final confirmation = await _confirmSale(context, label, price);
    if (confirmation == null || !mounted) return;
    final (quantity, paymentMethod) = confirmation;
    await api.recordQuickSale(
      label,
      price,
      quantity,
      paymentMethod: paymentMethod.apiValue,
    );
    await _load();
    if (mounted) {
      notify(
        context,
        '$quantity × $label · ${Formatters.money(price * quantity)}',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (total, count, bySize) = _today;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 2 × 2: um cartão por tamanho, cada um com a sua cor.
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.05,
          children: [
            for (final (i, (id, label, fallback))
                in GestaoApi.quickProducts.indexed)
              _SizeCard(
                label: label,
                price: _prices[id] ?? fallback,
                color: _SizeCard.colors[i % _SizeCard.colors.length],
                onTap: () => _sell(id, label, fallback),
              ),
          ],
        ),
        const SizedBox(height: 40),
        const Text('Total de hoje'),
        Text(
          Formatters.money(total),
          style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
        ),
        Text(
          count == 0
              ? 'Ainda sem vendas hoje'
              : '$count ${count == 1 ? 'venda' : 'vendas'} · bidões: '
                    '${[for (final (_, label, _) in GestaoApi.quickProducts)
                      if ((bySize[label] ?? 0) > 0) '${bySize[label]} × $label'].join(' · ')}',
        ),
      ],
    );
  }
}

/// Escolha grande do método de pagamento (Cash ou TPA).
class _PayOption extends StatelessWidget {
  const _PayOption({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    final fg = selected ? Colors.white : color;
    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 64,
        decoration: BoxDecoration(
          color: selected ? color : color.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? color : color.withValues(alpha: 0.35),
            width: 1.5,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: fg, size: 26),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: TextStyle(
                    color: fg,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.check_circle_rounded, color: fg, size: 20),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Cartão de um tamanho na venda rápida, com cor própria.
class _SizeCard extends StatelessWidget {
  const _SizeCard({
    required this.label,
    required this.price,
    required this.color,
    required this.onTap,
  });

  /// 5 L azul, 6 L verde-água, 10 L laranja, 20 L roxo.
  static const colors = [
    Color(0xFF1565C0),
    Color(0xFF00897B),
    Color(0xFFEF6C00),
    Color(0xFF6A1B9A),
  ];

  final String label;
  final double price;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color.withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: color.withValues(alpha: 0.45), width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.water_drop_rounded, color: color, size: 34),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              Formatters.money(price),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// Confirmação da venda: grande, animada, verde para confirmar e vermelho
/// para cancelar, com a quantidade de bidões (1 por omissão). Devolve a
/// quantidade confirmada, ou `null`. Tocar fora cancela.
Future<(int, PaymentMethod)?> _confirmSale(
  BuildContext context,
  String label,
  double price,
) async {
  final reduceMotion = MediaQuery.of(context).disableAnimations;
  return showGeneralDialog<(int, PaymentMethod)>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Cancelar',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: Duration(milliseconds: reduceMotion ? 1 : 280),
    pageBuilder: (context, _, _) =>
        _SaleConfirmDialog(label: label, price: price),
    transitionBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: ScaleTransition(
        scale: Tween(begin: 0.88, end: 1.0).animate(
          CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutBack,
            reverseCurve: Curves.easeInCubic,
          ),
        ),
        child: child,
      ),
    ),
  );
}

class _SaleConfirmDialog extends StatefulWidget {
  const _SaleConfirmDialog({required this.label, required this.price});

  final String label;
  final double price;

  @override
  State<_SaleConfirmDialog> createState() => _SaleConfirmDialogState();
}

class _SaleConfirmDialogState extends State<_SaleConfirmDialog> {
  int _quantity = 1;
  PaymentMethod _paymentMethod = PaymentMethod.dinheiro;

  String get label => widget.label;
  double get price => widget.price;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    Widget button(
      String text,
      IconData icon,
      Color bg,
      (int, PaymentMethod)? value,
    ) => Expanded(
      child: SizedBox(
        height: 58,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            textStyle: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          onPressed: () => Navigator.of(context).pop(value),
          icon: Icon(icon, size: 22),
          // Numa só linha: em ecrãs estreitos a letra encolhe, não parte.
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(text, maxLines: 1),
          ),
        ),
      ),
    );

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(24),
          elevation: 12,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: reduceMotion ? 1 : 0.6, end: 1),
                    duration: const Duration(milliseconds: 420),
                    curve: Curves.elasticOut,
                    builder: (context, v, child) =>
                        Transform.scale(scale: v, child: child),
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: const BoxDecoration(
                        color: AppTheme.successBg,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.water_drop_rounded,
                        size: 42,
                        color: AppTheme.success,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Confirmar venda',
                    style: TextStyle(
                      fontSize: 16,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Água $label',
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Método de pagamento'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _PayOption(
                        icon: Icons.payments_rounded,
                        label: 'Cash',
                        selected: _paymentMethod == PaymentMethod.dinheiro,
                        onTap: () => setState(
                          () => _paymentMethod = PaymentMethod.dinheiro,
                        ),
                      ),
                      const SizedBox(width: 12),
                      _PayOption(
                        icon: Icons.credit_card_rounded,
                        label: 'TPA',
                        selected: _paymentMethod == PaymentMethod.multicaxa,
                        onTap: () => setState(
                          () => _paymentMethod = PaymentMethod.multicaxa,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Quantos bidões vai abastecer (1 por omissão).
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton.filledTonal(
                        iconSize: 30,
                        onPressed: _quantity > 1
                            ? () => setState(() => _quantity--)
                            : null,
                        icon: const Icon(Icons.remove_rounded),
                      ),
                      SizedBox(
                        width: 110,
                        child: Column(
                          children: [
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 160),
                              transitionBuilder: (child, a) =>
                                  ScaleTransition(scale: a, child: child),
                              child: Text(
                                '$_quantity',
                                key: ValueKey(_quantity),
                                style: const TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            Text(
                              _quantity == 1 ? 'bidão' : 'bidões',
                              style: const TextStyle(
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton.filledTonal(
                        iconSize: 30,
                        onPressed: () => setState(() => _quantity++),
                        icon: const Icon(Icons.add_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_quantity > 1)
                    Text(
                      '$_quantity × ${Formatters.money(price)}',
                      style: const TextStyle(color: AppTheme.textSecondary),
                    ),
                  Text(
                    Formatters.money(price * _quantity),
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.success,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      button(
                        'Cancelar',
                        Icons.close_rounded,
                        AppTheme.danger,
                        null,
                      ),
                      const SizedBox(width: 12),
                      button(
                        'Confirmar',
                        Icons.check_rounded,
                        AppTheme.success,
                        (_quantity, _paymentMethod),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Entregas de hoje (e as expiradas ainda por resolver), do telemóvel.
class _TodayDeliveriesView extends StatefulWidget {
  const _TodayDeliveriesView();

  @override
  State<_TodayDeliveriesView> createState() => _TodayDeliveriesViewState();
}

class _TodayDeliveriesViewState extends State<_TodayDeliveriesView> {
  static const _pageSize = 7;
  int _page = 0;

  static Future<List<Json>> _load(GestaoApi api) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final all = await api.deliveries();
    bool today(Json d) {
      final at = d.date('rescheduledFor') ?? d.date('scheduledFor');
      return at != null &&
          !at.isBefore(start) &&
          at.isBefore(start.add(const Duration(days: 1)));
    }

    bool expired(Json d) => Labels.deadline(d)?.$1 == 'Expirada';
    return all.where((d) => today(d) || expired(d)).toList()..sort((a, b) {
      final ea = expired(a) ? 0 : 1, eb = expired(b) ? 0 : 1;
      if (ea != eb) return ea - eb;
      final x = a.date('rescheduledFor') ?? a.date('scheduledFor');
      final y = b.date('rescheduledFor') ?? b.date('scheduledFor');
      return x == null || y == null ? 0 : x.compareTo(y);
    });
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    return AsyncView<List<Json>>(
      load: () => _load(api),
      builder: (context, items, reload) {
        if (items.isEmpty) {
          return const MessageView(
            icon: Icons.local_shipping_outlined,
            title: 'Sem entregas hoje',
          );
        }
        final done = items.where((d) => d.str('status') == 'CONCLUIDA').length;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '$done de ${items.length} concluídas',
              style: const TextStyle(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 10),
            for (final d in items.skip(_page * _pageSize).take(_pageSize))
              _card(context, d, reload),
            if (items.length > _pageSize)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: _page > 0 ? () => setState(() => _page--) : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                    label: const Text('Anterior'),
                  ),
                  Text('${_page + 1} de ${(items.length / _pageSize).ceil()}'),
                  TextButton.icon(
                    onPressed: (_page + 1) * _pageSize < items.length
                        ? () => setState(() => _page++)
                        : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                    label: const Text('Seguinte'),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }

  static Widget _card(BuildContext context, Json d, VoidCallback reload) {
    final open = const {
      'PENDENTE',
      'EM_ROTA',
      'REMARCADA',
    }.contains(d.str('status'));
    final (label, tone, icon) =
        Labels.deadline(d) ?? Labels.delivery(d.str('status'));
    final courier = d.str('courierName');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  Formatters.time(
                    d.date('rescheduledFor') ?? d.date('scheduledFor'),
                  ),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    d.str('clientName', 'Cliente'),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                StatusPill(label, tone: tone, icon: icon),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${d.str('code')} · ${courier.isEmpty ? 'Sem entregador' : courier}',
              style: const TextStyle(color: AppTheme.textSecondary),
            ),
            if (open) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  await rescheduleDelivery(context, d);
                  reload();
                },
                icon: const Icon(Icons.event_repeat, size: 18),
                label: const Text('Remarcar'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Novo cliente (porta-a-porta): nome, telefone, endereço da Caála e tipo
/// (subscrito com plano, ou anônimo sem contrato). Enquanto escreve, procura
/// no telemóvel clientes com o mesmo nome ou telefone. Depois de gravar,
/// mantém a quadra para a casa seguinte.
class _NewClientView extends StatefulWidget {
  const _NewClientView();

  @override
  State<_NewClientView> createState() => _NewClientViewState();
}

class _NewClientViewState extends State<_NewClientView> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _block = TextEditingController();
  final _house = TextEditingController();
  final _apartment = TextEditingController();
  final _nameFocus = FocusNode();

  bool _building = false;
  bool _subscribed = true;
  String? _planId;
  List<Json> _plans = const [];
  List<Json> _sameName = const [];
  Json? _samePhone;
  Timer? _debounce;
  String? _error;
  bool _saving = false;

  GestaoApi get _api => context.read<AppServices>().api;

  @override
  void initState() {
    super.initState();
    _api.plans().then((plans) {
      if (!mounted) return;
      final active = plans.where((p) => p['active'] != false).toList();
      setState(() {
        _plans = active;
        // Por omissão: Plano Normal (6 000 Kz, de 5 em 5 dias).
        _planId ??=
            active.any(
              (p) => p.str('id') == '00000000-0000-4000-9000-000000000001',
            )
            ? '00000000-0000-4000-9000-000000000001'
            : active.isEmpty
            ? null
            : active.first.str('id');
      });
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [_name, _phone, _block, _house, _apartment]) {
      c.dispose();
    }
    _nameFocus.dispose();
    super.dispose();
  }

  void _check() {
    _debounce?.cancel();
    final api = _api;
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      final name = _name.text.trim().toLowerCase();
      final phone = _validPhone.hasMatch(_phone.text)
          ? PhoneNormalizer.tryNormalize(_phone.text)
          : null;
      final all = await api.clients(query: name.length >= 3 ? name : null);
      final byPhone = phone == null
          ? null
          : (await api.clients(query: phone.substring(4)))
                .where((c) => c.str('phone') == phone)
                .firstOrNull;
      if (!mounted) return;
      setState(() {
        _sameName = name.length < 3
            ? const []
            : all
                  .where((c) => c.str('name').toLowerCase().contains(name))
                  .toList();
        _samePhone = byPhone;
      });
    });
  }

  static const _nameMax = 60;

  /// Nome com espaços normalizados.
  String get _cleanName => _name.text.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Pelo menos nome e apelido, cada um com 2 letras ou mais.
  bool get _hasTwoNames {
    final parts = _cleanName.split(' ');
    return parts.length >= 2 && parts.every((p) => p.length >= 2);
  }

  static final _vowel = RegExp(
    r"[aeiouyáàâãéèêíìîóòôõúùûü]",
    caseSensitive: false,
  );
  static final _consonantRun = RegExp(
    r"[bcdfghjklmnpqrstvwxzç]{4,}",
    caseSensitive: false,
  );
  static final _tripleLetter = RegExp(r"(.)\1\1", caseSensitive: false);
  // Começo com 3 consoantes só em casos reais (Ndjamba, Christopher…).
  static final _badStart = RegExp(
    r"^(?!ndj|chr|sch|str|spr|scr|nts|ngw|nkw|mbw)[bcdfghjklmnpqrstvwxzç]{3}",
    caseSensitive: false,
  );
  static final _badEnd = RegExp(
    r"[bcdfghjklmnpqrstvwxzç]{3}$",
    caseSensitive: false,
  );
  static final _qWithoutU = RegExp(r"q(?!u)", caseSensitive: false);

  /// Parece um nome a sério (rejeita "sxfasdfasnhg", "qwe", "asdf"): cada
  /// palavra (1.º, 2.º, 3.º nome…) tem vogais, no máximo 3 consoantes
  /// seguidas, não começa nem acaba com 3 consoantes, "q" só com "u", sem
  /// letras repetidas 3 vezes e, nas palavras longas, pelo menos 1 vogal em
  /// cada 4 letras. Aceita Nzinga, Mbuta, Ndjamba, Schmidt…
  static bool _plausibleWord(String word) {
    final w = word.replaceAll(RegExp(r"['-]"), '');
    if (w.isEmpty) return true;
    if (w.length > 20) return false;
    if (_vowel.allMatches(w).isEmpty) return false;
    final core = w.replaceFirst(
      RegExp(r'^(sch|chr)', caseSensitive: false),
      '',
    );
    if (_consonantRun.hasMatch(core) || _tripleLetter.hasMatch(w)) {
      return false;
    }
    if (_badStart.hasMatch(w) || _badEnd.hasMatch(w)) return false;
    if (_qWithoutU.hasMatch(w)) return false;
    if (core.length >= 5 &&
        _vowel.allMatches(core).length / core.length < 0.25) {
      return false;
    }
    return true;
  }

  bool get _plausibleName => _cleanName.split(' ').every(_plausibleWord);

  String? get _nameError => _cleanName.isNotEmpty && !_plausibleName
      ? 'Nome inválido: verifique a escrita'
      : null;

  String? get _nameHelper =>
      _cleanName.isNotEmpty && _plausibleName && !_hasTwoNames
      ? 'Escreva o nome e o apelido'
      : null;

  /// Telefone angolano: 9 dígitos, a começar por 9.
  static final _validPhone = RegExp(r'^9\d{8}$');

  String? get _phoneError {
    final d = _phone.text;
    if (d.isNotEmpty && !d.startsWith('9'))
      return 'O número deve começar por 9';
    return null;
  }

  String? get _phoneHelper {
    final d = _phone.text;
    if (d.isEmpty || !d.startsWith('9') || d.length == 9) return null;
    final left = 9 - d.length;
    return 'Faltam $left ${left == 1 ? 'dígito' : 'dígitos'}';
  }

  double get _planPrice =>
      _plans
          .where((p) => p.str('id') == _planId)
          .firstOrNull
          ?.amount('price') ??
      0;

  Future<void> _save() async {
    final block = _block.text.trim();
    final house = _house.text.trim();
    final apt = _apartment.text.trim();
    final phone = PhoneNormalizer.tryNormalize(_phone.text);
    String? error;
    if (!_plausibleName) {
      error = 'Nome inválido: verifique a escrita.';
    } else if (!_hasTwoNames) {
      error = 'Indique o nome e o apelido.';
    } else if (phone == null || !_validPhone.hasMatch(_phone.text)) {
      error = 'Telefone inválido: 9 dígitos, a começar por 9.';
    } else if (_samePhone != null) {
      error = 'Este telefone já é de ${_samePhone!.str('name')}.';
    } else if ((int.tryParse(block) ?? 0) <= 0) {
      error = 'Indique o número da quadra.';
    } else if (house.isEmpty) {
      error = _building
          ? 'Indique o número do prédio.'
          : 'Indique o número da casa.';
    } else if (_building && apt.isEmpty) {
      error = 'Indique o número do apartamento.';
    } else if (_subscribed && _planId == null) {
      error = 'Escolha o plano.';
    }
    setState(() => _error = error);
    if (error != null) return;
    setState(() => _saving = true);
    final api = _api;
    try {
      final name = _cleanName;
      final id = await api.createClient(
        name: name,
        phone: phone!,
        phoneRaw: _phone.text.trim(),
        block: block,
        residenceType: _building ? 'PREDIO' : 'CASA',
        building: house,
        apartment: _building ? apt : null,
        reference: _building
            ? 'Quadra $block, Prédio $house, Ap. $apt'
            : 'Quadra $block, Casa $house',
        customerType: _subscribed ? 'SUBSCRITO' : 'ANONIMO',
      );
      if (_subscribed) {
        await api.subscribe(
          clientId: id,
          planId: _planId!,
          startsOn: DateTime.now(),
        );
      }
      if (_subscribed && _planPrice > 0) {
        await api.recordPayment(
          clientId: id,
          amount: _planPrice,
          method: 'DINHEIRO',
          category: 'Subscrição',
          description: 'Subscrição · $name',
        );
      }
      if (!mounted) return;
      notify(context, '$name registado.');
      // Casa seguinte: mantém a quadra, o tipo e o plano.
      setState(() {
        _name.clear();
        _phone.clear();
        _house.clear();
        _apartment.clear();
        _sameName = const [];
        _samePhone = null;
      });
      _nameFocus.requestFocus();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const gap = Padding(
      padding: EdgeInsets.symmetric(vertical: 14),
      child: Divider(height: 1),
    );

    /// Título de cada bloco (ícone + nome), sem numeração.
    Widget step(IconData icon, String title) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, size: 17, color: scheme.primary),
          ),
          const SizedBox(width: 10),
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );

    Widget hint(String text, Color color, IconData icon) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: TextStyle(color: color)),
          ),
        ],
      ),
    );

    final total = _subscribed ? _planPrice : 0;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
            children: [
              step(Icons.person_outline_rounded, 'Nome'),
              TextField(
                controller: _name,
                focusNode: _nameFocus,
                textCapitalization: TextCapitalization.words,
                // Só letras (com acentos), espaços, hífen e apóstrofo; até 60.
                maxLength: _nameMax,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                    RegExp(r"[A-Za-zÀ-ÖØ-öø-ÿ' -]"),
                  ),
                ],
                decoration: InputDecoration(
                  hintText: 'Nome e apelido',
                  helperText: _nameHelper,
                  errorText: _nameError,
                ),
                onChanged: (_) {
                  setState(() {});
                  _check();
                },
              ),
              if (_sameName.isNotEmpty)
                hint(
                  'Já existe: ${_sameName.take(3).map((c) => '${c.str('name')} (${c.str('phone')}, Q${c.str('block')})').join('; ')}',
                  AppTheme.warning,
                  Icons.info_outline_rounded,
                ),
              gap,
              step(Icons.phone_outlined, 'Telefone'),
              TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                // Só números, no máximo 9 dígitos (o +244 já vem fixo).
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(9),
                ],
                decoration: InputDecoration(
                  hintText: '923456789',
                  prefixText: '+244 ',
                  counterText: '',
                  errorText: _phoneError,
                  helperText: _phoneHelper,
                ),
                onChanged: (_) {
                  setState(() {});
                  _check();
                },
              ),
              if (_samePhone != null)
                hint(
                  'Este telefone já é de ${_samePhone!.str('name')} (Quadra ${_samePhone!.str('block')}).',
                  AppTheme.danger,
                  Icons.error_outline_rounded,
                ),
              gap,
              step(Icons.place_outlined, 'Endereço'),
              Row(
                children: [
                  SizedBox(
                    width: 110,
                    child: TextField(
                      controller: _block,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(2),
                      ],
                      decoration: const InputDecoration(labelText: 'Quadra'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _FieldToggle<bool>(
                      value: _building,
                      onChanged: (v) => setState(() => _building = v),
                      options: const [
                        (false, Icons.house_outlined, 'Casa'),
                        (true, Icons.apartment_outlined, 'Prédio'),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _house,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(4),
                      ],
                      decoration: InputDecoration(
                        labelText: _building ? 'Nº do prédio' : 'Nº da casa',
                      ),
                    ),
                  ),
                  if (_building) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _apartment,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(4),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Nº do apartamento',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              gap,
              step(Icons.badge_outlined, 'Tipo de cliente'),
              _FieldToggle<bool>(
                value: _subscribed,
                onChanged: (v) => setState(() => _subscribed = v),
                options: const [
                  (true, Icons.event_repeat, 'Subscrito'),
                  (false, Icons.water_drop_outlined, 'Anônimo'),
                ],
              ),
              const SizedBox(height: 12),
              if (_subscribed)
                DropdownButtonFormField<String>(
                  initialValue: _planId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Plano'),
                  items: [
                    for (final p in _plans)
                      DropdownMenuItem(
                        value: p.str('id'),
                        child: Text(
                          '${p.str('name')} · ${Formatters.money(p.amount('price'))}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _planId = v),
                )
              else
                Text(
                  'Sem contrato ou mensalidade. Pague apenas as entregas que solicitar.',
                  style: const TextStyle(color: AppTheme.textSecondary),
                ),
              if (_error != null)
                hint(_error!, AppTheme.danger, Icons.error_outline_rounded),
            ],
          ),
        ),
        // Barra fixa: total e registar.
        Material(
          elevation: 8,
          color: scheme.surface,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _subscribed ? 'Total' : 'Sem pagamento agora',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _subscribed ? Formatters.money(total) : '—',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.success,
                        foregroundColor: Colors.white,
                        // O tema estica os botões a toda a largura; numa
                        // linha, ao lado do total, isso parte o ecrã.
                        minimumSize: const Size(0, 52),
                      ),
                      onPressed: _saving || _samePhone != null ? null : _save,
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Registar'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Escolha entre opções com o mesmo formato dos campos de texto (altura,
/// cantos e contorno); a opção escolhida fica realçada.
class _FieldToggle<T> extends StatelessWidget {
  const _FieldToggle({
    required this.value,
    required this.onChanged,
    required this.options,
  });

  final T value;
  final ValueChanged<T> onChanged;
  final List<(T, IconData, String)> options;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 56,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        // Cada opção ocupa a altura toda da caixa.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (v, icon, label) in options)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                decoration: BoxDecoration(
                  color: v == value ? scheme.primary : Colors.transparent,
                  boxShadow: v == value
                      ? [
                          BoxShadow(
                            color: scheme.primary.withValues(alpha: 0.28),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(11),
                  onTap: () => onChanged(v),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        icon,
                        size: 18,
                        color: v == value
                            ? scheme.onPrimary
                            : AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: v == value ? scheme.onPrimary : null,
                            fontWeight: v == value
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Clientes (operador): pesquisa, filtro por tipo e lista paginada de 7 em
/// 7; tocar abre a ficha (só consulta). Tudo do telemóvel.
class _ClientsView extends StatefulWidget {
  const _ClientsView();

  @override
  State<_ClientsView> createState() => _ClientsViewState();
}

class _ClientsViewState extends State<_ClientsView> {
  static const _pageSize = 7;
  final _search = TextEditingController();
  Timer? _debounce;
  String? _type; // null = todos; 'SUBSCRITO' / 'ANONIMO'
  int _page = 0;
  List<(Json, bool, Json?)>? _rows;

  GestaoApi get _api => context.read<AppServices>().api;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = _api;
    final clients = await api.clients(query: _search.text.trim(), limit: 5000);
    final subs = <String, Json>{
      for (final s in await api.allSubscriptions())
        if (s.str('status') == 'ATIVA') s.str('clientId'): s,
    };
    final rows =
        [
          for (final c in clients)
            (
              c,
              c.str('customerType') == 'SUBSCRITO' ||
                  subs.containsKey(c.str('id')),
              subs[c.str('id')],
            ),
        ]..sort(
          (a, b) => a.$1
              .str('name')
              .toLowerCase()
              .compareTo(b.$1.str('name').toLowerCase()),
        );
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _page = 0;
    });
  }

  static String address(Json c) {
    final building = c.str('building');
    final apt = c.str('apartment');
    if (const {'PREDIO', 'APARTAMENTO'}.contains(c.str('residenceType'))) {
      return 'Quadra ${c.str('block')} · Prédio $building${apt.isEmpty ? '' : ', Ap. $apt'}';
    }
    return 'Quadra ${c.str('block')}${building.isEmpty ? '' : ' · Casa $building'}';
  }

  Future<void> _open((Json, bool, Json?) row) async {
    final api = _api;
    final id = row.$1.str('id');
    final deliveries =
        (await api.deliveries()).where((d) => d.str('clientId') == id).toList()
          ..sort(
            (a, b) => b.str('scheduledFor').compareTo(a.str('scheduledFor')),
          );
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) =>
          _ClientSheet(row: row, deliveries: deliveries.take(5).toList()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final all = _rows;
    final rows = all
        ?.where(
          (r) => switch (_type) {
            'SUBSCRITO' => r.$2,
            'ANONIMO' => const {
              'ANONIMO',
              'INDEPENDENTE',
            }.contains(r.$1.str('customerType')),
            _ => true,
          },
        )
        .toList();
    final pages = rows == null ? 0 : (rows.length / _pageSize).ceil();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _search,
          onChanged: (_) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 250), _load);
          },
          decoration: const InputDecoration(
            hintText: 'Nome, telefone ou código',
            prefixIcon: Icon(Icons.search_rounded),
          ),
        ),
        const SizedBox(height: 12),
        _FieldToggle<String?>(
          value: _type,
          onChanged: (v) => setState(() {
            _type = v;
            _page = 0;
          }),
          options: const [
            (null, Icons.groups_outlined, 'Todos'),
            ('SUBSCRITO', Icons.event_repeat, 'Subscritos'),
            ('ANONIMO', Icons.water_drop_outlined, 'Anônimos'),
          ],
        ),
        const SizedBox(height: 12),
        if (rows == null)
          const Center(child: CircularProgressIndicator())
        else if (rows.isEmpty)
          const MessageView(icon: Icons.groups_outlined, title: 'Sem clientes')
        else ...[
          Text(
            '${rows.length} ${rows.length == 1 ? 'cliente' : 'clientes'}',
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 8),
          for (final r in rows.skip(_page * _pageSize).take(_pageSize))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Panel(
                padding: EdgeInsets.zero,
                child: ListTile(
                  onTap: () => _open(r),
                  leading: CircleAvatar(
                    backgroundColor: scheme.primaryContainer,
                    child: Text(
                      r.$1.str('name').isEmpty
                          ? '?'
                          : r.$1.str('name')[0].toUpperCase(),
                      style: TextStyle(color: scheme.primary),
                    ),
                  ),
                  title: Text(
                    r.$1.str('name'),
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      r.$1.str('phone'),
                      address(r.$1),
                      if (r.$3 != null) r.$3!.str('planName', 'Plano'),
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: StatusPill(
                    r.$2 ? 'Subscrito' : 'Indep.',
                    tone: r.$2 ? Tone.info : Tone.neutral,
                  ),
                ),
              ),
            ),
          if (pages > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton.icon(
                  onPressed: _page > 0 ? () => setState(() => _page--) : null,
                  icon: const Icon(Icons.chevron_left_rounded),
                  label: const Text('Anterior'),
                ),
                Text('${_page + 1} de $pages'),
                TextButton.icon(
                  onPressed: _page + 1 < pages
                      ? () => setState(() => _page++)
                      : null,
                  icon: const Icon(Icons.chevron_right_rounded),
                  label: const Text('Seguinte'),
                ),
              ],
            ),
        ],
      ],
    );
  }
}

/// Ficha do cliente (só consulta).
class _ClientSheet extends StatelessWidget {
  const _ClientSheet({required this.row, required this.deliveries});

  final (Json, bool, Json?) row;
  final List<Json> deliveries;

  @override
  Widget build(BuildContext context) {
    final (c, subscribed, sub) = row;
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppTheme.textSecondary),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
    );
    Widget title(String t) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
    );

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      c.str('name'),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  StatusPill(
                    subscribed ? 'Subscrito' : 'Anônimo',
                    tone: subscribed ? Tone.info : Tone.neutral,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              line(Icons.badge_outlined, c.str('code')),
              line(Icons.phone_outlined, c.str('phone')),
              line(Icons.place_outlined, _ClientsViewState.address(c)),
              if (sub != null) ...[
                title('Subscrição'),
                line(Icons.event_repeat, sub.str('planName', 'Plano')),
                line(
                  Icons.water_drop_outlined,
                  '${sub['doneInCycle'] ?? 0} de ${sub['deliveriesInCycle'] ?? 0} entregas feitas neste ciclo',
                ),
                if (sub.str('nextDelivery').isNotEmpty)
                  line(
                    Icons.event_outlined,
                    'Próxima: ${Formatters.date(sub.date('nextDelivery'))}',
                  ),
              ],
              title('Últimas entregas'),
              if (deliveries.isEmpty)
                const Text(
                  'Ainda sem entregas.',
                  style: TextStyle(color: AppTheme.textSecondary),
                )
              else
                for (final d in deliveries)
                  line(
                    Icons.local_shipping_outlined,
                    '${Formatters.date(d.date('rescheduledFor') ?? d.date('scheduledFor'))} · '
                    '${Labels.delivery(d.str('status')).$1}'
                    '${d.str('courierName').isEmpty ? '' : ' · ${d.str('courierName')}'}',
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tipos de venda do operador, pela descrição gravada em cada movimento.
enum _SaleKind {
  quick('Venda rápida', 'Venda rápida · ', Icons.water_drop_outlined),
  subscription('Subscrições', 'Subscrição · ', Icons.event_repeat),
  kit('Kits', 'Kit galão + dispensador · ', Icons.inventory_2_outlined);

  const _SaleKind(this.label, this.prefix, this.icon);
  final String label;
  final String prefix;
  final IconData icon;

  static _SaleKind? of(String description) {
    for (final k in values) {
      if (description.startsWith(k.prefix)) return k;
    }
    return null;
  }
}

/// Vendas de hoje (operador): total do dia, resumo por tipo e lista
/// paginada de 7 em 7, só de consulta. Do telemóvel.
class _TodaySalesView extends StatefulWidget {
  const _TodaySalesView();

  @override
  State<_TodaySalesView> createState() => _TodaySalesViewState();
}

class _TodaySalesViewState extends State<_TodaySalesView> {
  static const _pageSize = 7;
  List<(_SaleKind, Json)>? _sales;
  _SaleKind? _filter;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AppServices>().api;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day);
    final list = <(_SaleKind, Json)>[];
    for (final m in await api.movements(size: 100000)) {
      if (m.str('movementType') != 'ENTRADA') continue;
      final at = m.date('occurredAt');
      if (at == null || at.isBefore(start)) continue;
      final kind = _SaleKind.of(m.str('description'));
      if (kind != null) list.add((kind, m));
    }
    if (mounted) setState(() => _sales = list);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sales = _sales;
    if (sales == null) return const Center(child: CircularProgressIndicator());

    final total = sales.fold<double>(0, (t, s) => t + s.$2.amount('amount'));
    final bottles = <String, int>{};
    for (final s in sales.where((s) => s.$1 == _SaleKind.quick)) {
      final bits = s.$2.str('description').split('· ').last.split(' × ');
      final qty = bits.length > 1 ? int.tryParse(bits[1]) ?? 1 : 1;
      bottles[bits.first] = (bottles[bits.first] ?? 0) + qty;
    }
    final shown = _filter == null
        ? sales
        : sales.where((s) => s.$1 == _filter).toList();
    final pages = (shown.length / _pageSize).ceil();

    Widget summary(_SaleKind k) {
      final items = sales.where((s) => s.$1 == k).toList();
      final sum = items.fold<double>(0, (t, s) => t + s.$2.amount('amount'));
      final detail = k == _SaleKind.quick && bottles.isNotEmpty
          ? [
              for (final (_, label, _) in GestaoApi.quickProducts)
                if ((bottles[label] ?? 0) > 0) '${bottles[label]}×$label',
            ].join(' ')
          : '${items.length} ${items.length == 1 ? 'venda' : 'vendas'}';
      return Panel(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(k.icon, color: scheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    k.label,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    detail,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              Formatters.money(sum),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Total de hoje',
            style: TextStyle(color: AppTheme.textSecondary),
          ),
          Text(
            Formatters.money(total),
            style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
          ),
          Text(
            '${sales.length} ${sales.length == 1 ? 'venda' : 'vendas'}',
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 14),
          for (final k in _SaleKind.values) ...[
            summary(k),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
          _FieldToggle<_SaleKind?>(
            value: _filter,
            onChanged: (v) => setState(() {
              _filter = v;
              _page = 0;
            }),
            options: const [
              (null, Icons.receipt_long_outlined, 'Todas'),
              (_SaleKind.quick, Icons.water_drop_outlined, 'Rápida'),
              (_SaleKind.subscription, Icons.event_repeat, 'Subscr.'),
              (_SaleKind.kit, Icons.inventory_2_outlined, 'Kits'),
            ],
          ),
          const SizedBox(height: 12),
          if (shown.isEmpty)
            const MessageView(
              icon: Icons.receipt_long_outlined,
              title: 'Ainda sem vendas hoje',
            )
          else ...[
            for (final s in shown.skip(_page * _pageSize).take(_pageSize))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Panel(
                  padding: EdgeInsets.zero,
                  child: ListTile(
                    leading: Text(
                      Formatters.time(s.$2.date('occurredAt')),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    title: Text(
                      s.$2.str('description').substring(s.$1.prefix.length),
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${s.$1.label} · ${Labels.paymentMethods[s.$2.str('paymentMethod')] ?? s.$2.str('paymentMethod')}',
                    ),
                    trailing: Text(
                      Formatters.money(s.$2.amount('amount')),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppTheme.success,
                      ),
                    ),
                  ),
                ),
              ),
            if (pages > 1)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: _page > 0 ? () => setState(() => _page--) : null,
                    icon: const Icon(Icons.chevron_left_rounded),
                    label: const Text('Anterior'),
                  ),
                  Text('${_page + 1} de $pages'),
                  TextButton.icon(
                    onPressed: _page + 1 < pages
                        ? () => setState(() => _page++)
                        : null,
                    icon: const Icon(Icons.chevron_right_rounded),
                    label: const Text('Seguinte'),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

