import 'package:sqflite_sqlcipher/sqflite.dart';

/// Connection policy, not a schema/key migration. Financial commits stay durable.
class DatabaseConnectionPolicy {
  static const busyTimeoutMs = 5000;
  static Future<void> configure(Database db) async {
    await db.rawQuery('PRAGMA journal_mode=WAL');
    await db.execute('PRAGMA synchronous=FULL');
    await db.rawQuery('PRAGMA busy_timeout=$busyTimeoutMs');
    await db.execute('PRAGMA foreign_keys=ON');
    final settings = await read(db);
    if (settings['journal_mode']?.toString().toLowerCase() != 'wal' ||
        settings['synchronous'] != 2 ||
        settings['foreign_keys'] != 1 ||
        settings['busy_timeout'] != busyTimeoutMs) {
      throw StateError(
        'Database durability configuration could not be verified.',
      );
    }
  }

  static Future<Map<String, Object?>> read(Database db) async {
    final result = <String, Object?>{};
    for (final key in [
      'journal_mode',
      'synchronous',
      'foreign_keys',
      'busy_timeout',
    ]) {
      final rows = await db.rawQuery('PRAGMA $key');
      result[key] = rows.isEmpty ? null : rows.first.values.first;
    }
    return result;
  }
}
