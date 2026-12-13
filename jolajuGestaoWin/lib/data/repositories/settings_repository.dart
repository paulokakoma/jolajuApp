import 'quick_sale.dart';
import 'dart:convert';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../local/app_database.dart';

class SettingsRepository {
  SettingsRepository({required this.database});

  final AppDatabase database;

  static const String apiBaseUrlKey = 'api_base_url';
  static const String productsKey = 'products.cache';
  static const String lastSyncKey = 'sync.last_at';

  /// Preço por omissão quando ainda não há produtos guardados.
  static const double fallbackBottlePrice = 1500;

  /// Produtos vindos do servidor, guardados para usar sem ligação.
  Future<List<Map<String, dynamic>>> cachedProducts() async {
    final raw = await get(productsKey);
    if (raw == null) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
    } on FormatException {
      return const [];
    }
  }

  Future<void> cacheProducts(List<Map<String, dynamic>> products) =>
      set(productsKey, jsonEncode(products));

  /// Preço do garrafão: o do primeiro produto ativo guardado.
  Future<double> bottlePrice() async {
    for (final p in await cachedProducts()) {
      if (p['active'] == false) continue;
      // Os produtos da venda rápida (5 L, 6 L, 20 L) não contam aqui.
      if (QuickProduct.isQuick(p['id']?.toString())) continue;
      final price = (p['unitPrice'] as num?)?.toDouble();
      if (price != null && price > 0) return price;
    }
    return fallbackBottlePrice;
  }

  Future<String?> get(String key) async {
    final rows = await database.db.query(
      'app_settings',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> set(String key, String value) async {
    await database.db.insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> remove(String key) async {
    await database.db.delete(
      'app_settings',
      where: 'key = ?',
      whereArgs: [key],
    );
  }
}
