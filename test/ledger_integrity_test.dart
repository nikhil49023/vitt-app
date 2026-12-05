import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vitt_app/core/services/data_service.dart';
import 'package:vitt_app/core/services/database_helper.dart';

void main() {
  sqfliteFfiInit();
  late Database db;
  late DatabaseHelper ledger;
  final now = DateTime.now();
  final first = DateTime(
    now.year,
    now.month,
  ).toIso8601String().substring(0, 10);
  Map<String, dynamic> entry([double amount = 50]) => {
    'amount': amount,
    'description': 'Sample coffee',
    'category': 'Food & Dining',
    'date': first,
    'type': 'expense',
    'paymentMethod': 'Manual',
  };
  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    ledger = DatabaseHelper.forTesting(db);
    await db.execute(
      '''CREATE TABLE transactions (
      id INTEGER PRIMARY KEY AUTOINCREMENT, amount REAL NOT NULL,
      description TEXT NOT NULL, category TEXT NOT NULL, date TEXT NOT NULL,
      type TEXT NOT NULL, paymentMethod TEXT, merchant TEXT, is_synced INTEGER,
      notes TEXT, balance REAL, account_last4 TEXT, bank TEXT, source_hash TEXT UNIQUE)''',
    );
    await db.execute(
      'CREATE TABLE budgets (category TEXT PRIMARY KEY, limit_amount REAL, spent_amount REAL, period TEXT)',
    );
    await db.insert('budgets', {
      'category': 'Food & Dining',
      'limit_amount': 1000,
      'spent_amount': 0,
      'period': 'monthly',
    });
  });
  tearDown(() => db.close());
  Future<double> spent() async =>
      ((await db.query('budgets')).single['spent_amount'] as num).toDouble();

  test(
    'simultaneous source delivery commits exactly once, manual repeats remain separate',
    () async {
      final results = await Future.wait(
        List.generate(
          10,
          (_) => ledger.insertTransaction({
            ...entry(),
            'source_hash': 'same-source',
          }),
        ),
      );
      expect(results.where((id) => id > 0), hasLength(1));
      expect(results.where((id) => id == -2), hasLength(9));
      await ledger.insertTransaction(entry());
      await ledger.insertTransaction(entry());
      expect(await db.query('transactions'), hasLength(3));
      expect(await spent(), 150);
    },
  );
  test(
    'failed budget update rolls back ledger and leaves the source key retryable',
    () async {
      await db.execute(
        "CREATE TRIGGER fail_budget BEFORE UPDATE ON budgets BEGIN SELECT RAISE(ABORT, 'simulated disk failure'); END",
      );
      expect(
        await ledger.insertTransaction({...entry(), 'source_hash': 'retry'}),
        -1,
      );
      expect(await db.query('transactions'), isEmpty);
      expect(await spent(), 0);
      await db.execute('DROP TRIGGER fail_budget');
      expect(
        await ledger.insertTransaction({...entry(), 'source_hash': 'retry'}),
        greaterThan(0),
      );
      expect(await spent(), 50);
    },
  );
  test('invalid amounts never enter totals', () async {
    for (final value in [0, double.nan, double.infinity, 'not money', null]) {
      expect(await ledger.insertTransaction({...entry(), 'amount': value}), -1);
    }
    expect(await db.query('transactions'), isEmpty);
  });
  test(
    'partial edit preserves amount, timestamp, notes, type and source',
    () async {
      final id = await ledger.insertTransaction({
        ...entry(),
        'notes': 'Keep me',
        'source_hash': 'original',
        'type': 'income',
      });
      final before = await ledger.getTransactionById(id);
      expect(await ledger.updateTransaction({'id': id, 'category': 'Gift'}), 1);
      final after = await ledger.getTransactionById(id);
      expect(after, {...before!, 'category': 'Gift'});
      expect(await ledger.updateTransaction({'id': id, 'amount': 0}), 0);
      expect(await ledger.getTransactionById(id), after);
    },
  );
  test(
    'update and delete keep budgets consistent including the first day',
    () async {
      final id = await ledger.insertTransaction(entry());
      expect(await spent(), 50);
      expect(await ledger.updateTransaction({'id': id, 'amount': 75}), 1);
      expect(await spent(), 75);
      expect(await ledger.deleteTransaction(id), 1);
      expect(await spent(), 0);
    },
  );
  test(
    'future month excluded; date-only and ISO dates share month boundaries',
    () async {
      await ledger.insertTransaction(entry());
      await db.insert('transactions', {
        ...entry(25),
        'date': '${first}T12:00:00.000',
      });
      await ledger.insertTransaction({
        ...entry(900),
        'date': DateTime(now.year, now.month + 1).toIso8601String(),
      });
      await ledger.recalculateBudgetSpending();
      expect(await spent(), 75);
      final summary = await ledger.getTransactionSummary(
        startDate: '${first}T00:00:00.000',
        endDate: first,
      );
      expect(summary!['total_expenses'], 75);
    },
  );
  test(
    'batch failure is atomic and does not allocate arbitrary goals or budgets',
    () async {
      await expectLater(
        ledger.insertTransactionsBatch([entry(), entry(0)]),
        throwsFormatException,
      );
      expect(await db.query('transactions'), isEmpty);
      final ids = await ledger.insertTransactionsBatch([
        entry(),
        {...entry(100), 'category': 'Investment Returns', 'type': 'income'},
      ]);
      expect(ids.every((id) => id > 0), isTrue);
      expect(await db.query('budgets'), hasLength(1));
      expect(await spent(), 50);
    },
  );
  test('identical same-day imported rows stay distinct and re-import is idempotent', () async {
    Map<String, dynamic> chai() => {...entry(20), 'import_source': 'pdf'};
    final first = await ledger.insertTransactionsBatch([chai(), chai()]);
    expect(first.every((id) => id > 0), isTrue);
    final again = await ledger.insertTransactionsBatch([chai(), chai()]);
    expect(again, [-2, -2]);
    expect(await db.query('transactions'), hasLength(2));
  });
  test('reviewed statement import is atomic, keeps twins, skips re-import', () async {
    final data = DataService.forTesting(ledger);
    final rows = [
      {'date': first, 'description': 'Chai', 'amount': 20.0, 'type': 'expense', 'category': 'Food & Dining'},
      {'date': first, 'description': 'Chai', 'amount': 20.0, 'type': 'expense', 'category': 'Food & Dining'},
      {'date': first, 'description': 'Salary', 'amount': 5000.0, 'type': 'income', 'category': 'Income'},
      {'date': first, 'description': 'Bad', 'amount': 0, 'type': 'expense'},
    ];
    final firstRun = await data.importTransactionsBatch(rows);
    expect((firstRun.saved, firstRun.duplicates), (3, 0));
    final again = await data.importTransactionsBatch(rows);
    expect((again.saved, again.duplicates), (0, 3));
    expect(await db.query('transactions'), hasLength(3));
  });
  test(
    'a missing source column fails closed without changing schema or dropping identity',
    () async {
      await db
          .execute('ALTER TABLE transactions DROP COLUMN source_hash')
          .catchError((_) async {
            await db.execute('DROP TABLE transactions');
            await db.execute(
              'CREATE TABLE transactions (id INTEGER PRIMARY KEY, amount REAL, description TEXT, category TEXT, date TEXT, type TEXT, paymentMethod TEXT, merchant TEXT)',
            );
          });
      expect(
        await ledger.insertTransaction({
          ...entry(),
          'source_hash': 'must-survive',
        }),
        -1,
      );
      expect(await db.query('transactions'), isEmpty);
      final cols = await db.rawQuery('PRAGMA table_info(transactions)');
      expect(cols.any((c) => c['name'] == 'source_hash'), isFalse);
    },
  );
}
