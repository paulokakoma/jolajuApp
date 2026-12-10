import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../local/app_database.dart';

class SettingsRepository {
  SettingsRepository({required this.database});

  final AppDatabase database;

  static const String apiBaseUrlKey = 'api_base_url';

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
