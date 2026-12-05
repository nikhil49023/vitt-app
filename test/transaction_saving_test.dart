import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vitt_app/core/constants/categories.dart';
import 'package:vitt_app/core/services/transaction_categorizer.dart';
import 'package:vitt_app/core/services/native_pdf_parser.dart';
import 'package:vitt_app/core/services/database_helper.dart';

void main() {
  sqfliteFfiInit();
  late Database db;

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        amount REAL NOT NULL,
        description TEXT NOT NULL,
        category TEXT NOT NULL,
        date TEXT NOT NULL,
        type TEXT NOT NULL,
        paymentMethod TEXT,
        merchant TEXT,
        is_synced INTEGER DEFAULT 0,
        notes TEXT,
        balance REAL,
        account_last4 TEXT,
        bank TEXT,
        source_hash TEXT UNIQUE
      )
    ''');
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_transactions_source_hash ON transactions(source_hash)',
    );
  });

  tearDown(() => db.close());

  group('Transaction Saving and Sanitization Tests', () {
    test('Manual transactions strip unexpected columns and persist cleanly', () async {
      // Input map containing non-schema keys like userId, import_source, etc.
      final dirtyRow = {
        'amount': 250.0,
        'description': 'Lunch at Subway',
        'category': 'Food & Dining',
        'date': '2026-09-15',
        'type': 'expense',
        'paymentMethod': 'Manual',
        'merchant': 'Subway',
        'userId': 'usr_123',
        'user_id': 'usr_123',
        'import_source': 'manual_input',
        'extra_garbage_field': true,
      };

      // Sanitize against allowed columns (matching DatabaseHelper logic)
      const allowedColumns = {
        'id', 'amount', 'description', 'category', 'date', 'type',
        'paymentMethod', 'merchant', 'is_synced', 'notes', 'balance',
        'account_last4', 'bank', 'source_hash',
      };
      final sanitized = Map<String, dynamic>.from(dirtyRow)
        ..removeWhere((key, _) => !allowedColumns.contains(key));

      final id = await db.insert('transactions', sanitized);
      expect(id, greaterThan(0));

      final rows = await db.query('transactions', where: 'id = ?', whereArgs: [id]);
      expect(rows.length, 1);
      expect(rows.first['description'], 'Lunch at Subway');
      expect(rows.first['amount'], 250.0);
      expect(rows.first['paymentMethod'], 'Manual');
    });

    test('Multiple manual transactions with same amount and name are NOT treated as duplicate imports', () async {
      final tx1 = {
        'amount': 50.0,
        'description': 'Chai',
        'category': 'Food & Dining',
        'date': '2026-09-15',
        'type': 'expense',
        'paymentMethod': 'Manual',
      };

      final tx2 = {
        'amount': 50.0,
        'description': 'Chai',
        'category': 'Food & Dining',
        'date': '2026-09-15',
        'type': 'expense',
        'paymentMethod': 'Manual',
      };

      final id1 = await db.insert('transactions', tx1);
      final id2 = await db.insert('transactions', tx2);

      expect(id1, greaterThan(0));
      expect(id2, greaterThan(0));
      expect(id1, isNot(id2));

      final total = await db.query('transactions');
      expect(total.length, 2);
    });

    test('Document imports with identical source_hash are deduplicated', () async {
      final doc1 = {
        'amount': 500.0,
        'description': 'Electricity Bill',
        'category': 'Utilities',
        'date': '2026-09-15',
        'type': 'expense',
        'paymentMethod': 'Document Import',
        'source_hash': 'hash_bescom_500_20260915',
      };

      final doc2 = {
        'amount': 500.0,
        'description': 'Electricity Bill',
        'category': 'Utilities',
        'date': '2026-09-15',
        'type': 'expense',
        'paymentMethod': 'Document Import',
        'source_hash': 'hash_bescom_500_20260915',
      };

      final id1 = await db.insert('transactions', doc1, conflictAlgorithm: ConflictAlgorithm.ignore);
      expect(id1, greaterThan(0));

      // Second identical import should conflict on source_hash and return 0 (ignored)
      final id2 = await db.insert('transactions', doc2, conflictAlgorithm: ConflictAlgorithm.ignore);
      expect(id2, 0);

      final count = await db.query('transactions');
      expect(count.length, 1);
    });
  });

  group('UPI Mis-classification Prevention Tests', () {
    test('Common UPI transactions are NOT misclassified as EMI & Loans or Transfer', () {
      final testCases = [
        // Raw text -> expected category
        ('Swiggy Order', 'Food & Dining'),
        ('Zomato Online Ordering', 'Food & Dining'),
        ('Starbucks Coffee India', 'Food & Dining'),
        ('Blinkit Quick Delivery', 'Groceries'),
        ('Zepto Instant Groceries', 'Groceries'),
        ('Amazon Seller Services', 'Shopping'),
        ('Flipkart Internet Private', 'Shopping'),
        ('Netflix Subscription', 'Entertainment'),
        ('Spotify Premium', 'Entertainment'),
        ('Bescom Electricity Payment', 'Utilities'),
        ('Airtel Prepaid Recharge', 'Utilities'),
        ('Apollo Pharmacy Health', 'Healthcare'),
        ('Uber India Systems', 'Transportation'),
        ('Ola Cabs Mobility', 'Transportation'),
      ];

      for (final tc in testCases) {
        final cat = TransactionCategorizer.categorize(tc.$1);
        expect(cat, tc.$2, reason: 'Failed for: ${tc.$1}');
        expect(cat, isNot('EMI & Loans'), reason: '${tc.$1} should not be EMI & Loans');
        expect(cat, isNot('Transfer'), reason: '${tc.$1} should not be Transfer');
      }
    });

    test('Legitimate loans and EMIs are accurately recognized', () {
      final loanCases = [
        'HDFC Home Loan EMI',
        'SBI Car Loan Installment',
        'ICICI Personal Loan',
        'Bajaj Finserv EMI',
        'Bajaj Finance EMI',
        'Credit Card Bill Payment',
        'Kreditbee Loan',
        'Simpl BNPL',
        'LazyPay PayLater',
      ];

      for (final desc in loanCases) {
        final cat = TransactionCategorizer.categorize(desc);
        expect(cat, 'EMI & Loans', reason: 'Failed for: $desc');
      }
    });

    test('Legitimate transfers and salaries are accurately recognized', () {
      expect(TransactionCategorizer.categorize('Self Transfer to Savings'), 'Transfer');
      expect(TransactionCategorizer.categorize('Fund Transfer to Rahul'), 'Transfer');
      expect(TransactionCategorizer.categorize('Account Transfer'), 'Transfer');
      expect(TransactionCategorizer.categorize('Transfer'), 'Transfer');

      expect(TransactionCategorizer.categorize('Salary Credited for Sept'), 'Salary & Income');
      expect(TransactionCategorizer.categorize('Monthly Payroll Wages'), 'Salary & Income');
      expect(TransactionCategorizer.categorize('Inward Remittance from Client'), 'Salary & Income');
    });

    test('Categories.categorize mirrors the clean rules', () {
      expect(Categories.categorize('Swiggy'), 'Food & Dining');
      expect(Categories.categorize('Zomato'), 'Food & Dining');
      expect(Categories.categorize('Blinkit'), 'Groceries');
      expect(Categories.categorize('HDFC Home Loan EMI'), 'EMI & Loans');
      expect(Categories.categorize('Self Transfer'), 'Transfer');
      expect(Categories.categorize('Salary Credited'), 'Salary & Income');
    });

    test('Full UPI statement with multi-bank rails categorizes each row properly', () {
      final upiStatement = '''
01/09/2026 UPI/DR/12345/Swiggy/HDFC/swiggy@okhdfcbank 350.00
02/09/2026 UPI/DR/67890/Zomato/SBI/zomato@oksbi 420.00
03/09/2026 UPI/DR/11223/Zepto/ICICI/zepto@icici 210.00
04/09/2026 UPI/DR/44556/Uber/AXIS/uber@axisbank 190.00
05/09/2026 HDFC LOAN EMI 15000.00
06/09/2026 SALARY CREDITED 65000.00 CR
''';

      final txs = NativePdfParser.parseTextForTransactions(upiStatement);
      expect(txs.length, greaterThanOrEqualTo(4));

      // Verify no food/grocery transaction was misclassified as EMI or Transfer
      for (final tx in txs) {
        final desc = tx['description'].toString().toLowerCase();
        final cat = tx['category'].toString();
        if (desc.contains('swiggy') || desc.contains('zomato')) {
          expect(cat, 'Food & Dining');
        } else if (desc.contains('zepto')) {
          expect(cat, 'Groceries');
        } else if (desc.contains('uber')) {
          expect(cat, 'Transportation');
        } else if (desc.contains('loan')) {
          expect(cat, 'EMI & Loans');
        } else if (desc.contains('salary')) {
          expect(cat, 'Salary & Income');
        }
      }
    });
  });

  group('Universal Transaction Format Resilience Tests', () {
    test('parseRobustAmount handles all international and Indian currency formats', () {
      expect(DatabaseHelper.parseRobustAmount('₹ 1,250.50'), 1250.50);
      expect(DatabaseHelper.parseRobustAmount('Rs. 500'), 500.0);
      expect(DatabaseHelper.parseRobustAmount('INR 12,000.00'), 12000.0);
      expect(DatabaseHelper.parseRobustAmount('-350.00'), 350.0);
      expect(DatabaseHelper.parseRobustAmount('(250.00)'), 250.0);
      expect(DatabaseHelper.parseRobustAmount('1.250,50'), 1250.50);
      expect(DatabaseHelper.parseRobustAmount('1,250'), 1250.0);
      expect(DatabaseHelper.parseRobustAmount('\$99.99'), 99.99);
      expect(DatabaseHelper.parseRobustAmount(450), 450.0);
      expect(DatabaseHelper.parseRobustAmount(450.75), 450.75);
      expect(DatabaseHelper.parseRobustAmount(null), 0.0);
      expect(DatabaseHelper.parseRobustAmount(''), 0.0);
      expect(DatabaseHelper.parseRobustAmount('invalid_amount'), 0.0);
    });

    test('parseRobustType normalizes diverse direction indicators and inferences', () {
      // Direct tokens
      expect(DatabaseHelper.parseRobustType('income', null, ''), 'income');
      expect(DatabaseHelper.parseRobustType('credit', null, ''), 'income');
      expect(DatabaseHelper.parseRobustType('CR', null, ''), 'income');
      expect(DatabaseHelper.parseRobustType('deposit', null, ''), 'income');
      expect(DatabaseHelper.parseRobustType('+', null, ''), 'income');

      expect(DatabaseHelper.parseRobustType('expense', null, ''), 'expense');
      expect(DatabaseHelper.parseRobustType('debit', null, ''), 'expense');
      expect(DatabaseHelper.parseRobustType('DR', null, ''), 'expense');
      expect(DatabaseHelper.parseRobustType('withdrawal', null, ''), 'expense');
      expect(DatabaseHelper.parseRobustType('-', null, ''), 'expense');

      // Inferred from amount strings
      expect(DatabaseHelper.parseRobustType(null, '500.00 CR', 'Transfer'), 'income');
      expect(DatabaseHelper.parseRobustType(null, '500.00 DR', 'Transfer'), 'expense');

      // Inferred from description keywords
      expect(DatabaseHelper.parseRobustType(null, null, 'Monthly Salary Credited'), 'income');
      expect(DatabaseHelper.parseRobustType(null, null, 'Cashback received'), 'income');
      expect(DatabaseHelper.parseRobustType(null, null, 'Tax Refund'), 'income');
      expect(DatabaseHelper.parseRobustType(null, null, 'Chai Point'), 'expense');
    });

    test('parseRobustDate handles DateTime, timestamps, Indian formats, and named months', () {
      // DateTime
      expect(DatabaseHelper.parseRobustDate(DateTime(2026, 9, 15)), '2026-09-15');

      // ISO string
      expect(DatabaseHelper.parseRobustDate('2026-09-15T10:30:00Z'), '2026-09-15');
      expect(DatabaseHelper.parseRobustDate('2026-09-15'), '2026-09-15');

      // Indian / British (DD/MM/YYYY, DD-MM-YYYY, DD.MM.YYYY)
      expect(DatabaseHelper.parseRobustDate('15/09/2026'), '2026-09-15');
      expect(DatabaseHelper.parseRobustDate('15-09-2026'), '2026-09-15');
      expect(DatabaseHelper.parseRobustDate('15.09.2026'), '2026-09-15');

      // Named months
      expect(DatabaseHelper.parseRobustDate('15 Jan 2026'), '2026-01-15');
      expect(DatabaseHelper.parseRobustDate('15-Jan-2026'), '2026-01-15');
      expect(DatabaseHelper.parseRobustDate('Jan 15, 2026'), '2026-01-15');

      // Relative
      final todayStr = DatabaseHelper.parseRobustDate('today');
      expect(todayStr, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));

      // Millisecond timestamp (1768435200000 = 2026-01-15 UTC approx)
      final fromMs = DatabaseHelper.parseRobustDate(1768435200000);
      expect(fromMs, contains('2026-'));
    });

    test('normalizeTransactionRow parses arbitrary key aliases and extraneous fields', () {
      // Format A: typical CSV/accounting export
      final formatA = {
        'amt': '₹ 1,500.00',
        'narration': 'Chai Point Koramangala',
        'txType': 'DR',
        'dateTime': '15/09/2026',
        'payment_mode': 'UPI',
        'bank_name': 'HDFC Bank',
        'card_last4': '4321',
        'extra_garbage_payload': {'token': 'xyz'},
      };
      final normA = DatabaseHelper.normalizeTransactionRow(formatA);
      expect(normA['amount'], 1500.0);
      expect(normA['description'], 'Chai Point Koramangala');
      expect(normA['type'], 'expense');
      expect(normA['date'], '2026-09-15');
      expect(normA['paymentMethod'], 'UPI');
      expect(normA['bank'], 'HDFC Bank');
      expect(normA['account_last4'], '4321');
      expect(normA.containsKey('extra_garbage_payload'), isFalse);

      // Format B: third-party biller / LLM tool call
      final formatB = {
        'total': '1250',
        'title': 'Bescom Electricity Bill',
        'direction': 'debit',
        'day': 'today',
        'notes': 'Monthly bill paid on time',
      };
      final normB = DatabaseHelper.normalizeTransactionRow(formatB);
      expect(normB['amount'], 1250.0);
      expect(normB['description'], 'Bescom Electricity Bill');
      expect(normB['category'], 'Utilities');
      expect(normB['type'], 'expense');
      expect(normB['notes'], 'Monthly bill paid on time');

      // Format C: salary slip / payout
      final formatC = {
        'value': '85,000.00',
        'particulars': 'Monthly Salary Credited Acme Corp',
        'flow': 'inflow',
        'timestamp': '2026-09-01',
      };
      final normC = DatabaseHelper.normalizeTransactionRow(formatC);
      expect(normC['amount'], 85000.0);
      expect(normC['type'], 'income');
      expect(normC['category'], 'Salary & Income');
      expect(normC['date'], '2026-09-01');
    });

    test('Database can insert transactions from any arbitrary format without throwing', () async {
      final formats = [
        // 1. Standard map
        {'amount': 100.0, 'description': 'Standard Entry', 'category': 'Food & Dining', 'date': '2026-09-15', 'type': 'expense'},
        // 2. String amount with currency & Indian date
        {'amount': '₹ 450.50', 'description': 'Coffee Shop', 'date': '12/09/2026', 'type': 'DR'},
        // 3. Aliased keys (amt, narration, direction, day)
        {'amt': '1,200', 'narration': 'Blinkit Instant Groceries', 'direction': 'expense', 'day': '15-Sep-2026'},
        // 4. Aliased keys (total, title, flow)
        {'total': 850.0, 'title': 'Uber Commute', 'flow': 'outflow'},
        // 5. Income from client (price, particulars, credit)
        {'price': '5,000.00', 'particulars': 'Freelance payment received', 'type': 'credit'},
        // 6. Map with 15 extraneous fields
        {
          'amount': 320.0,
          'description': 'Subway Wrap',
          'category': 'Food & Dining',
          'userId': 'usr_999',
          'raw_response': 'ok',
          'http_code': 200,
          'status': 'completed',
          'device_id': 'android_14',
          'signature': 'abc123xyz',
        },
      ];

      for (final raw in formats) {
        final normalized = DatabaseHelper.normalizeTransactionRow(raw);
        final rowToInsert = Map<String, dynamic>.from(normalized)
          ..removeWhere((k, _) => !DatabaseHelper.transactionColumns.contains(k));
        final id = await db.insert('transactions', rowToInsert);
        expect(id, greaterThan(0));
      }

      final total = await db.query('transactions');
      expect(total.length, greaterThanOrEqualTo(6));
    });
  });
}
