import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'app_database.dart';

/// Dados do servidor guardados no telemóvel. Os ecrãs leem sempre daqui;
/// a sincronização mantém-nos atualizados.
class LocalStore {
  LocalStore(this._database);

  final AppDatabase _database;

  Future<Database> get _db => _database.database;

  Future<List<Map<String, dynamic>>> all(String type) async {
    final rows = await (await _db).query(
      'entities',
      columns: ['json'],
      where: 'type = ?',
      whereArgs: [type],
    );
    return [for (final r in rows) _decode(r['json'])];
  }

  Future<Map<String, dynamic>?> get(String type, String id) async {
    final rows = await (await _db).query(
      'entities',
      columns: ['json'],
      where: 'type = ? AND id = ?',
      whereArgs: [type, id],
    );
    return rows.isEmpty ? null : _decode(rows.first['json']);
  }

  /// Grava a entidade (substitui a anterior).
  Future<void> put(
    String type,
    String id,
    Map<String, dynamic> json, {
    DatabaseExecutor? txn,
  }) async {
    await (txn ?? await _db).insert('entities', {
      'type': type,
      'id': id,
      'json': jsonEncode(json),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Apaga a entidade guardada.
  Future<void> remove(String type, String id, {DatabaseExecutor? txn}) async {
    await (txn ?? await _db).delete(
      'entities',
      where: 'type = ? AND id = ?',
      whereArgs: [type, id],
    );
  }

  /// Junta [patch] à entidade guardada (alteração feita no telemóvel).
  Future<void> merge(String type, String id, Map<String, dynamic> patch) async {
    final current = await get(type, id) ?? <String, dynamic>{'id': id};
    await put(type, id, {...current, ...patch});
  }

  Future<Object?> snapshot(String key) async {
    final rows = await (await _db).query(
      'snapshots',
      columns: ['json'],
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : jsonDecode(rows.first['json'] as String);
  }

  Future<void> saveSnapshot(String key, Object? value) async {
    await (await _db).insert('snapshots', {
      'key': key,
      'json': jsonEncode(value),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<String?> meta(String key) async {
    final rows = await (await _db).query(
      'app_meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setMeta(String key, String value) async {
    await (await _db).insert('app_meta', {
      'key': key,
      'value': value,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) async =>
      (await _db).transaction(action);

  static Map<String, dynamic> _decode(Object? raw) =>
      Map<String, dynamic>.from(jsonDecode(raw as String) as Map);
}
