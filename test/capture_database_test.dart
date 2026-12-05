import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vitt_app/core/services/notification_capture_store.dart';
import 'package:vitt_app/core/services/notification_detection.dart';
import 'package:vitt_app/core/services/confirmed_financial_write_service.dart';

void main() {
  sqfliteFfiInit();
  late Database db;
  final date = DateTime(2026, 9, 12);
  final row = {
    'amount': 50.0,
    'description': 'Cafe',
    'category': 'Food & Dining',
    'date': date.toIso8601String(),
    'type': 'expense',
  };
  final payload = {
    'event_id': 'first',
    'package': 'com.phonepe.app',
    'timestamp': date.millisecondsSinceEpoch,
    'text': 'You paid ₹50 to Cafe',
  };
  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute(
      'CREATE TABLE transactions (id INTEGER PRIMARY KEY, amount REAL NOT NULL CHECK(amount>0), description TEXT NOT NULL, category TEXT, date TEXT, type TEXT, paymentMethod TEXT, merchant TEXT, notes TEXT, balance REAL, account_last4 TEXT, bank TEXT, is_synced INTEGER, source_hash TEXT UNIQUE)',
    );
    await db.execute(
      'CREATE TABLE budgets (category TEXT PRIMARY KEY, limit_amount REAL, spent_amount REAL, period TEXT)',
    );
    await db.execute(
      'CREATE TABLE goals (id INTEGER PRIMARY KEY, name TEXT, target_amount REAL, saved_amount REAL, deadline TEXT)',
    );
    await db.execute(
      'CREATE TABLE scheduled_payments (id INTEGER PRIMARY KEY, name TEXT, amount REAL, category TEXT, due_date TEXT, frequency TEXT, is_autopay INTEGER, is_active INTEGER)',
    );
  });
  tearDown(() => db.close());
  NotificationDetection detected(Map<String, dynamic> data) =>
      NotificationDetection(
        DetectionDisposition.accepted,
        'Completed',
        'com.phonepe.app',
        date,
        transaction: data,
      );
  test(
    'commit before acknowledgment: replay produces one posting and receipt',
    () async {
      expect(
        await NotificationCaptureStore.persist(db, payload, detected(row)),
        isNotNull,
      );
      expect(
        await NotificationCaptureStore.persist(db, payload, detected(row)),
        isNull,
      );
      expect(await db.query('transactions'), hasLength(1));
      expect(await db.query('notification_receipts'), hasLength(1));
    },
  );
  test(
    'failed transaction never commits its receipt; retry succeeds',
    () async {
      await expectLater(
        NotificationCaptureStore.persist(
          db,
          payload,
          detected({...row, 'amount': -1}),
        ),
        throwsA(isA<DatabaseException>()),
      );
      expect(await db.query('notification_receipts'), isEmpty);
      expect(
        await NotificationCaptureStore.persist(db, payload, detected(row)),
        isNotNull,
      );
    },
  );
  test(
    'separate purchases remain separate; reference redelivery deduplicates',
    () async {
      await NotificationCaptureStore.persist(db, payload, detected(row));
      await NotificationCaptureStore.persist(db, {
        ...payload,
        'event_id': 'second',
        'timestamp': 2,
      }, detected(row));
      final reference = {
        ...payload,
        'event_id': 'reference',
        'text': 'Paid ₹50 UPI Ref: 123456789012',
      };
      await NotificationCaptureStore.persist(db, reference, detected(row));
      await NotificationCaptureStore.persist(db, {
        ...reference,
        'event_id': 'redelivery',
      }, detected(row));
      expect(await db.query('transactions'), hasLength(3));
    },
  );
  test(
    'undo retains the reference receipt so later redelivery cannot repost',
    () async {
      final ref = {...payload, 'text': 'You paid ₹50 UPI Ref: 123456789012'};
      await NotificationCaptureStore.persist(db, ref, detected(row));
      await NotificationCaptureStore.undoPosting(db, 'first');
      await NotificationCaptureStore.persist(db, {
        ...ref,
        'event_id': 'later-delivery',
      }, detected(row));
      expect(await db.query('transactions'), isEmpty);
      expect(await db.query('notification_reviews'), hasLength(1));
    },
  );
  test('review excluded from totals; rejected payload not retained', () async {
    await NotificationCaptureStore.persist(
      db,
      payload,
      NotificationDetection(
        DetectionDisposition.review,
        'Uncertain',
        'com.phonepe.app',
        date,
        transaction: row,
      ),
    );
    await NotificationCaptureStore.persist(
      db,
      {...payload, 'event_id': 'rejected', 'text': 'private job offer'},
      NotificationDetection(
        DetectionDisposition.rejected,
        'Not financial',
        'com.indeed',
        date,
      ),
    );
    expect(await db.query('transactions'), isEmpty);
    expect(await db.query('notification_reviews'), hasLength(1));
    expect(
      (await db.query('notification_receipts')).toString(),
      isNot(contains('private job offer')),
    );
  });
  test(
    'confirmed action request is one-shot; a fresh identical purchase is allowed',
    () async {
      final writes = ConfirmedFinancialWriteService(database: db);
      await writes.commit('request-1', 'add_transaction', row);
      await writes.commit('request-1', 'add_transaction', row);
      await writes.commit('request-2', 'add_transaction', row);
      expect(await db.query('transactions'), hasLength(2));
    },
  );
  test(
    'checklist failure rolls back all prior writes and confirmation receipt',
    () async {
      final writes = ConfirmedFinancialWriteService(database: db);
      await db.insert('budgets', {
        'category': 'Food & Dining',
        'limit_amount': 100,
      });
      await expectLater(
        writes.commit('batch-1', 'checklist', {
          'approved_items': [
            {'type': 'add_transaction', 'data': row},
            {
              'type': 'create_budget',
              'data': {
                'name': 'Food',
                'category': 'Food & Dining',
                'amount': 200,
              },
            },
          ],
        }),
        throwsA(isA<DatabaseException>()),
      );
      expect(await db.query('transactions'), isEmpty);
      expect(await db.query('confirmed_actions'), isEmpty);
    },
  );
}
