import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'database_helper.dart';

/// Embedding Cache for storing computed embeddings in SQLite
/// Avoids redundant computation and enables offline access
class EmbeddingCache {
  static final EmbeddingCache _instance = EmbeddingCache._internal();
  factory EmbeddingCache() => _instance;
  EmbeddingCache._internal();

  Database? _database;
  bool _initialized = false;

  /// Initialize the cache database
  Future<void> initialize() async {
    if (_initialized) return;

    try {
      _database = await _initDatabase();
      _initialized = true;
      debugPrint('[EmbeddingCache] Initialized successfully');
    } catch (e) {
      debugPrint('[EmbeddingCache] Initialization error: $e');
    }
  }

  /// Get cached embedding for text
  Future<List<double>?> getEmbedding(String text, {int dimension = 256}) async {
    if (!_initialized) await initialize();

    try {
      final textHash = _hashText(text);

      final result = await _database?.query(
        'embeddings',
        where: 'text_hash = ? AND dimension = ?',
        whereArgs: [textHash, dimension],
        limit: 1,
      );

      if (result != null && result.isNotEmpty) {
        final blob = result.first['embedding'] as Uint8List;
        final embedding = _blobToEmbedding(blob);
        final displayStr = text.length < 50 ? text : text.substring(0, 50);
        debugPrint('[EmbeddingCache] Cache hit for text: $displayStr...');
        return embedding;
      }

      final displayStr = text.length < 50 ? text : text.substring(0, 50);
      debugPrint('[EmbeddingCache] Cache miss for text: $displayStr...');
      return null;
    } catch (e) {
      debugPrint('[EmbeddingCache] Get embedding error: $e');
      return null;
    }
  }

  /// Cache embedding for text
  Future<void> cacheEmbedding(
    String text,
    List<double> embedding, {
    int dimension = 256,
  }) async {
    if (!_initialized) await initialize();

    try {
      final textHash = _hashText(text);
      final blob = _embeddingToBlob(embedding);

      await _database?.insert(
        'embeddings',
        {
          'text_hash': textHash,
          'embedding': blob,
          'dimension': dimension,
          'created_at': DateTime.now().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      final displayStr = text.length < 50 ? text : text.substring(0, 50);
      debugPrint('[EmbeddingCache] Cached embedding for text: $displayStr...');
    } catch (e) {
      debugPrint('[EmbeddingCache] Cache embedding error: $e');
    }
  }

  /// Check if embedding is cached
  Future<bool> isCached(String text, {int dimension = 256}) async {
    if (!_initialized) await initialize();

    try {
      final textHash = _hashText(text);

      final result = await _database?.query(
        'embeddings',
        where: 'text_hash = ? AND dimension = ?',
        whereArgs: [textHash, dimension],
        limit: 1,
      );

      return result != null && result.isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  /// Get cache statistics
  Future<CacheStats> getStats() async {
    if (!_initialized) await initialize();

    try {
      final count = await _database?.rawQuery(
        'SELECT COUNT(*) as count FROM embeddings',
      );
      final totalSize = await _database?.rawQuery(
        'SELECT SUM(LENGTH(embedding)) as size FROM embeddings',
      );

      return CacheStats(
        entryCount: count?.first['count'] as int? ?? 0,
        totalSizeBytes: totalSize?.first['size'] as int? ?? 0,
      );
    } catch (e) {
      return CacheStats(entryCount: 0, totalSizeBytes: 0);
    }
  }

  /// Clear old entries (older than specified days)
  Future<void> clearOldEntries({int daysOld = 30}) async {
    if (!_initialized) await initialize();

    try {
      final cutoffDate = DateTime.now().subtract(Duration(days: daysOld));

      await _database?.delete(
        'embeddings',
        where: 'created_at < ?',
        whereArgs: [cutoffDate.toIso8601String()],
      );

      debugPrint('[EmbeddingCache] Cleared entries older than $daysOld days');
    } catch (e) {
      debugPrint('[EmbeddingCache] Clear old entries error: $e');
    }
  }

  /// Clear all cached embeddings
  Future<void> clearAll() async {
    if (!_initialized) await initialize();

    try {
      await _database?.delete('embeddings');
      debugPrint('[EmbeddingCache] Cleared all cached embeddings');
    } catch (e) {
      debugPrint('[EmbeddingCache] Clear all error: $e');
    }
  }

  /// Initialize database
  Future<Database> _initDatabase() async {
    final db = await DatabaseHelper().database;
    await _onCreate(db, 1);
    // Retire the old unencrypted, derived cache only after secure DB is usable.
    final oldPath = '${await getDatabasesPath()}/embedding_cache.db';
    if (await databaseExists(oldPath)) await deleteDatabase(oldPath);
    return db;
  }

  /// Create database tables
  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS embeddings(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        text_hash TEXT NOT NULL,
        embedding BLOB NOT NULL,
        dimension INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        UNIQUE(text_hash, dimension)
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_text_hash ON embeddings(text_hash)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_dimension ON embeddings(dimension)
    ''');
  }

  /// Hash text for cache key using SHA-256 (deterministic across app restarts)
  String _hashText(String text) {
    final bytes = utf8.encode(text);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  /// Convert embedding to blob
  Uint8List _embeddingToBlob(List<double> embedding) {
    final bytes = ByteData(embedding.length * 8);
    for (var i = 0; i < embedding.length; i++) {
      bytes.setFloat64(i * 8, embedding[i]);
    }
    return bytes.buffer.asUint8List();
  }

  /// Convert blob to embedding
  List<double> _blobToEmbedding(Uint8List blob) {
    final bytes = ByteData.view(blob.buffer);
    final embedding = <double>[];
    for (var i = 0; i < blob.length; i += 8) {
      embedding.add(bytes.getFloat64(i));
    }
    return embedding;
  }

  /// Dispose resources
  void dispose() {
    // The SQLCipher connection is shared and owned by DatabaseHelper.
    _database = null;
    _initialized = false;
  }
}

/// Cache statistics
class CacheStats {
  final int entryCount;
  final int totalSizeBytes;

  CacheStats({required this.entryCount, required this.totalSizeBytes});

  double get totalSizeMB => totalSizeBytes / (1024 * 1024);

  @override
  String toString() =>
      'CacheStats(entries: $entryCount, size: ${totalSizeMB.toStringAsFixed(2)} MB)';
}
