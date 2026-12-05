import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:sqflite/sqflite.dart';
import 'notification_detection.dart';

/// Lives inside VITT's SQLCipher database. Receipts and financial writes commit
/// together, so replay after a process death is safe.
class NotificationCaptureStore {
  static Future<void> ensureSchema(Database db) async {
    await db.execute(
      'CREATE TABLE IF NOT EXISTS notification_receipts (event_id TEXT PRIMARY KEY, disposition TEXT NOT NULL, reason TEXT NOT NULL, package TEXT NOT NULL, captured_at INTEGER NOT NULL, transaction_id INTEGER)',
    );
    final columns = await db.rawQuery(
      'PRAGMA table_info(notification_receipts)',
    );
    if (!columns.any((column) => column['name'] == 'source_hash')) {
      await db.execute(
        'ALTER TABLE notification_receipts ADD COLUMN source_hash TEXT',
      );
      await db.execute(
        'UPDATE notification_receipts SET source_hash = (SELECT source_hash FROM transactions WHERE transactions.id = notification_receipts.transaction_id)',
      );
    }
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_notification_receipt_source ON notification_receipts(source_hash)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS notification_reviews (event_id TEXT PRIMARY KEY, payload TEXT NOT NULL, candidate TEXT, reason TEXT NOT NULL, created_at INTEGER NOT NULL)',
    );
    await db.execute(
      'CREATE TABLE IF NOT EXISTS notification_category_rules (merchant TEXT PRIMARY KEY, category TEXT NOT NULL)',
    );
  }

  static String eventId(Map<String, dynamic> payload) =>
      payload['event_id']?.toString() ??
      sha256
          .convert(
            utf8.encode(
              jsonEncode([
                payload['package'],
                payload['timestamp'],
                payload['title'],
                payload['text'],
              ]),
            ),
          )
          .toString();

  static String sourceHash(
    Map<String, dynamic> payload,
    Map<String, dynamic> row,
  ) {
    final reference = RegExp(
      r'\b(?:utr|upi\s*ref(?:erence)?(?:\s*no)?|ref(?:erence)?(?:\s*no)?|transaction\s*id|txn\s*id)\s*[:#.-]?\s*([a-z0-9]{8,})\b',
      caseSensitive: false,
    ).firstMatch('${payload['title']} ${payload['text']}')?.group(1);
    return 'notification:${sha256.convert(utf8.encode(jsonEncode(reference == null ? [eventId(payload)] : [payload['package'], reference.toLowerCase(), row['amount'], row['type']])))}';
  }

  static Map<String, Object?> rowForInsert(Map<String, dynamic> row) => {
    for (final key in [
      'amount',
      'description',
      'category',
      'date',
      'type',
      'paymentMethod',
      'merchant',
      'notes',
      'balance',
      'account_last4',
      'bank',
    ])
      key: row[key],
    'is_synced': 0,
  };

  static Future<int?> persist(
    Database db,
    Map<String, dynamic> payload,
    NotificationDetection detection,
  ) async {
    await ensureSchema(db);
    return db.transaction((txn) async {
      final event = eventId(payload);
      if ((await txn.query(
        'notification_receipts',
        where: 'event_id = ?',
        whereArgs: [event],
        limit: 1,
      )).isNotEmpty) {
        return null;
      }
      int? id;
      String? captureHash;
      if (detection.disposition == DetectionDisposition.accepted) {
        final row = rowForInsert(detection.transaction!);
        captureHash = sourceHash(payload, detection.transaction!);
        row['source_hash'] = captureHash;
        final merchant = row['merchant']?.toString().trim().toLowerCase();
        if (merchant != null && merchant.isNotEmpty) {
          final rules = await txn.query(
            'notification_category_rules',
            where: 'merchant = ?',
            whereArgs: [merchant],
            limit: 1,
          );
          if (rules.isNotEmpty) row['category'] = rules.first['category'];
        }
        final existing = await txn.query(
          'transactions',
          columns: ['id'],
          where: 'source_hash = ?',
          whereArgs: [row['source_hash']],
          limit: 1,
        );
        final priorReceipt = await txn.query(
          'notification_receipts',
          columns: ['event_id'],
          where: 'source_hash = ?',
          whereArgs: [captureHash],
          limit: 1,
        );
        if (existing.isEmpty && priorReceipt.isEmpty) {
          id = await txn.insert('transactions', row);
        }
      } else if (detection.disposition == DetectionDisposition.review) {
        await txn.insert('notification_reviews', {
          'event_id': event,
          'payload': jsonEncode(payload),
          'candidate': detection.transaction == null
              ? null
              : jsonEncode(detection.transaction),
          'reason': detection.reason,
          'created_at': detection.timestamp.millisecondsSinceEpoch,
        });
      }
      await txn.insert('notification_receipts', {
        'event_id': event,
        'disposition': detection.disposition.name,
        'reason': detection.reason,
        'package': detection.package,
        'captured_at': detection.timestamp.millisecondsSinceEpoch,
        'transaction_id': id,
        'source_hash': captureHash,
      });
      return id;
    });
  }

  static Future<int> acceptReview(
    Database db,
    String eventId,
    Map<String, dynamic> corrected, {
    bool rememberCategory = false,
  }) async {
    final amount = corrected['amount'];
    if (amount is! num ||
        !amount.isFinite ||
        amount <= 0 ||
        !['income', 'expense'].contains(corrected['type']) ||
        (corrected['description']?.toString().trim().isEmpty ?? true) ||
        DateTime.tryParse(corrected['date']?.toString() ?? '') == null) {
      throw ArgumentError('Provide an amount, description, date and direction');
    }
    await ensureSchema(db);
    return db.transaction((txn) async {
      final reviews = await txn.query(
        'notification_reviews',
        where: 'event_id = ?',
        whereArgs: [eventId],
        limit: 1,
      );
      if (reviews.isEmpty) throw StateError('Review was already resolved');
      final payload =
          jsonDecode(reviews.first['payload'] as String)
              as Map<String, dynamic>;
      final row = rowForInsert(corrected);
      row['source_hash'] = sourceHash(payload, corrected);
      final duplicate = await txn.query(
        'transactions',
        columns: ['id'],
        where: 'source_hash = ?',
        whereArgs: [row['source_hash']],
        limit: 1,
      );
      if (duplicate.isNotEmpty) {
        throw StateError('This transaction is already recorded');
      }
      final id = await txn.insert('transactions', row);
      if (rememberCategory) {
        await txn.insert(
          'notification_category_rules',
          {
            'merchant': corrected['merchant'].toString().toLowerCase(),
            'category': corrected['category'],
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      await txn.update(
        'notification_receipts',
        {
          'disposition': 'accepted',
          'reason': 'Confirmed by you',
          'transaction_id': id,
        },
        where: 'event_id = ?',
        whereArgs: [eventId],
      );
      await txn.delete(
        'notification_reviews',
        where: 'event_id = ?',
        whereArgs: [eventId],
      );
      return id;
    });
  }

  /// Undo an automatic posting without losing the durable replay receipt.
  static Future<void> undoPosting(Database db, String eventId) async {
    await db.transaction((txn) async {
      final receipts = await txn.query(
        'notification_receipts',
        where: 'event_id = ?',
        whereArgs: [eventId],
        limit: 1,
      );
      if (receipts.isEmpty || receipts.first['transaction_id'] == null) return;
      final receipt = receipts.first;
      final rows = await txn.query(
        'transactions',
        where: 'id = ?',
        whereArgs: [receipt['transaction_id']],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final payload = {
        'event_id': eventId,
        'package': receipt['package'],
        'timestamp': receipt['captured_at'],
        'title': '',
        'text': '',
      };
      await txn.insert('notification_reviews', {
        'event_id': eventId,
        'payload': jsonEncode(payload),
        'candidate': jsonEncode(rows.first),
        'reason': 'Posting undone; correct or reject this item',
        'created_at': receipt['captured_at'],
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await txn.delete(
        'transactions',
        where: 'id = ?',
        whereArgs: [receipt['transaction_id']],
      );
      await txn.update(
        'notification_receipts',
        {
          'disposition': 'review',
          'reason': 'Undone by you',
          'transaction_id': null,
        },
        where: 'event_id = ?',
        whereArgs: [eventId],
      );
    });
  }
}
