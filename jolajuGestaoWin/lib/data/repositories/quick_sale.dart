import '../models/finance.dart';
import 'finance_repository.dart';
import 'settings_repository.dart';

/// Produto da venda rápida. Os ids são fixos para todos os aparelhos usarem
/// o mesmo preço (editável pela gestão, como produto).
class QuickProduct {
  const QuickProduct(this.id, this.label, this.defaultPrice);

  final String id;
  final String label;
  final double defaultPrice;

  static const all = [
    QuickProduct('00000000-0000-4000-8000-000000000005', '5 L', 150),
    QuickProduct('00000000-0000-4000-8000-000000000006', '6 L', 200),
    QuickProduct('00000000-0000-4000-8000-000000000010', '10 L', 450),
    QuickProduct('00000000-0000-4000-8000-000000000020', '20 L', 900),
  ];

  static bool isQuick(String? id) => all.any((p) => p.id == id);
}

/// Totais das vendas rápidas de hoje.
class QuickSaleTotals {
  const QuickSaleTotals(this.total, this.count, this.bySize);

  final double total;
  final int count;
  final Map<String, int> bySize;
}

/// Vendas rápidas (operador): gravadas no computador como entradas no
/// financeiro e enviadas ao servidor em segundo plano.
class QuickSales {
  QuickSales({required this.finance, required this.settings});

  final FinanceRepository finance;
  final SettingsRepository settings;

  static const category = 'Venda rápida';

  /// Preços atuais (os da gestão, ou os iniciais).
  Future<Map<String, double>> prices() async {
    final saved = {
      for (final p in await settings.cachedProducts())
        p['id']?.toString(): (p['unitPrice'] as num?)?.toDouble(),
    };
    return {
      for (final q in QuickProduct.all)
        q.id: (saved[q.id] ?? 0) > 0 ? saved[q.id]! : q.defaultPrice,
    };
  }

  /// [price] é o preço de um bidão; o movimento leva o total.
  Future<void> sell(
    QuickProduct product,
    double price,
    int quantity,
    String seller, {
    PaymentMethod paymentMethod = PaymentMethod.dinheiro,
  }) => finance.addMovement(
    type: MovementType.entrada,
    amount: price * quantity,
    category: category,
    description: describe(product.label, quantity),
    paymentMethod: paymentMethod,
    responsible: seller,
  );

  /// "Venda rápida · 20 L" ou "Venda rápida · 20 L × 3".
  static String describe(String label, int quantity) =>
      'Venda rápida · $label${quantity > 1 ? ' × $quantity' : ''}';

  static (String, int) parse(String description) {
    final part = description.split('· ').last;
    final bits = part.split(' × ');
    return (bits.first, bits.length > 1 ? int.tryParse(bits[1]) ?? 1 : 1);
  }

  Future<QuickSaleTotals> today() async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).toUtc();
    final rows = await finance.database.db.query(
      'finance_movements',
      columns: ['amount', 'description'],
      where: "category = ? AND movement_type = 'ENTRADA' AND occurred_at >= ?",
      whereArgs: [category, start.toIso8601String()],
    );
    var total = 0.0;
    final bySize = <String, int>{};
    for (final r in rows) {
      total += (r['amount'] as num?)?.toDouble() ?? 0;
      final (label, quantity) = parse('${r['description']}');
      bySize[label] = (bySize[label] ?? 0) + quantity;
    }
    return QuickSaleTotals(total, rows.length, bySize);
  }
}
