import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:vitt_app/core/models/models.dart';
import 'package:vitt_app/core/services/confirmed_financial_write_service.dart';
import 'package:vitt_app/core/services/data_service.dart';
import 'package:vitt_app/core/services/database_helper.dart';
import 'package:vitt_app/core/services/financial_action_validator.dart';
import 'package:vitt_app/core/services/financial_calculator.dart';
import 'package:vitt_app/core/services/local_tools_service.dart';
import 'package:vitt_app/core/services/scheduled_payment_dates.dart';
import 'package:vitt_app/core/services/transaction_duplicate_review.dart';
import 'package:vitt_app/core/services/upi_intent_service.dart';
import 'package:vitt_app/core/theme/sovereign_theme.dart';
import 'package:vitt_app/features/investment/investment_calculator_screen.dart';
import 'package:vitt_app/features/transactions/duplicate_review_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;
  sqfliteFfiInit();

  test('EMI rejects zero/negative tenure at zero and positive interest', () {
    for (final rate in [0.0, 8.5]) {
      for (final months in [0, -1]) {
        expect(
          () => FinancialCalculator.calculateEMI(
            principal: 100000,
            rate: rate,
            tenureMonths: months,
          ),
          throwsArgumentError,
        );
      }
    }
    final zero = FinancialCalculator.calculateEMI(
      principal: 120000,
      rate: 0,
      tenureMonths: 12,
    );
    expect(zero['emi'], 10000);
    expect(zero['total_payment'], 120000);
    expect(zero['total_interest'], 0);
    final regular = FinancialCalculator.calculateEMI(
      principal: 100000,
      rate: 12,
      tenureMonths: 12,
    );
    expect(regular['emi'], 8885);
    expect((regular['total_interest'] as double).isFinite, true);
  });

  test('nonfinite inputs cannot escape into rendered calculator results', () {
    for (final value in [double.nan, double.infinity, -1.0]) {
      expect(
        () => FinancialCalculator.calculateEMI(
          principal: value,
          rate: 8,
          tenureMonths: 12,
        ),
        throwsArgumentError,
      );
    }
    expect(
      () => FinancialCalculator.calculateEMI(
        principal: 100,
        rate: double.nan,
        tenureMonths: 12,
      ),
      throwsArgumentError,
    );
    expect(
      () => FinancialCalculator.calculateSIP(
        monthlyInvestment: 5000,
        expectedRate: 12,
        durationMonths: 0,
      ),
      throwsArgumentError,
    );
  });

  test('negative returns affect each monthly contribution', () {
    // Independent month-by-month balance, with end-of-month contributions.
    var balance = 10000.0;
    for (var month = 0; month < 12; month++) {
      balance = balance * (1 - 0.10 / 12) + 1000;
    }
    final negative = FinancialCalculator.calculateCompoundInterest(
      principal: 10000,
      rate: -10,
      years: 1,
      monthlyContribution: 1000,
    );
    expect(negative['total_amount'], balance.roundToDouble());
    expect(negative['interest_earned'], (balance - 22000).roundToDouble());
    final zero = FinancialCalculator.calculateCompoundInterest(
      principal: 10000,
      rate: 0,
      years: 1,
      monthlyContribution: 1000,
    );
    expect(zero['total_amount'], 22000);
    expect(negative['total_amount'], lessThan(zero['total_amount'] as num));
    expect(
      FinancialCalculator.calculateCompoundInterest(
        principal: 10000,
        rate: 12,
        years: 0,
      )['total_amount'],
      10000,
    );
  });

  test(
    'UPI parameters round trip Unicode, spaces, ampersands and percent signs once',
    () {
      const name = 'John Doe & Co / निखिल 50%';
      const note = 'Rent & Maintenance + tax #1';
      final uri = UpiIntentService().buildUpiUri(
        upiId: 'test@upi',
        recipientName: name,
        amount: 1000,
        note: note,
      );
      expect(uri.scheme, 'upi');
      expect(uri.host, 'pay');
      expect(uri.queryParameters, {
        'pa': 'test@upi',
        'pn': name,
        'am': '1000.00',
        'cu': 'INR',
        'tn': note,
      });
      expect(uri.toString(), isNot(contains('%2526')));
    },
  );

  test('calendar classification keeps today upcoming all day', () {
    for (final now in [
      DateTime(2026, 10, 5),
      DateTime(2026, 10, 5, 14, 30),
      DateTime(2026, 10, 5, 23, 59),
    ]) {
      expect(ScheduledPaymentDates.isOverdue('2026-10-05', now), false);
      expect(ScheduledPaymentDates.isUpcoming('2026-10-05', now), true);
      expect(ScheduledPaymentDates.isOverdue('2026-10-04', now), true);
      expect(ScheduledPaymentDates.isUpcoming('2026-10-06', now), true);
    }
    expect(
      ScheduledPaymentDates.isOverdue('2026-02-31', DateTime(2026, 10)),
      false,
    );
    expect(
      ScheduledPaymentDates.isUpcoming('invalid', DateTime(2026, 10)),
      false,
    );
  });

  test(
    'payment day labels compare calendar days rather than elapsed hours',
    () {
      final now = DateTime(2026, 10, 5, 23, 59);
      expect(ScheduledPaymentDates.daysUntil('2026-10-05', now), 0);
      expect(ScheduledPaymentDates.daysUntil('2026-10-06', now), 1);
      expect(ScheduledPaymentDates.daysUntil('2026-10-04', now), -1);
      expect(ScheduledPaymentDates.daysUntil('invalid', now), isNull);
    },
  );

  test('month, quarter and leap-year rollover preserve calendar anchors', () {
    final anchor = DateTime(2026, 1, 31);
    final feb = ScheduledPaymentDates.next(anchor, 'monthly', anchor)!;
    expect(feb, DateTime(2026, 2, 28));
    expect(
      ScheduledPaymentDates.next(feb, 'monthly', anchor),
      DateTime(2026, 3, 31),
    );
    expect(
      ScheduledPaymentDates.next(anchor, 'quarterly', anchor),
      DateTime(2026, 4, 30),
    );
    final leap = DateTime(2024, 2, 29);
    var date = leap;
    for (var year = 2025; year <= 2028; year++) {
      date = ScheduledPaymentDates.next(date, 'yearly', leap)!;
      expect(date, DateTime(year, 2, year == 2028 ? 29 : 28));
    }
    expect(ScheduledPaymentDates.next(anchor, 'once', anchor), isNull);
    expect(
      ScheduledPaymentDates.next(DateTime(2026, 12, 31), 'monthly', anchor),
      DateTime(2027, 1, 31),
    );
  });

  TransactionModel purchase(
    int id, {
    String description = 'Morning Chai',
    String type = 'expense',
    String merchant = 'Tea shop',
    int hour = 8,
  }) => TransactionModel(
    id: id,
    date: DateTime(2026, 10, 5, hour),
    amount: 20,
    description: description,
    type: type,
    merchant: merchant,
    category: 'Food & Dining',
  );
  test(
    'same day and amount alone do not mark distinct transactions as repeats',
    () {
      final first = purchase(1);
      expect(
        TransactionDuplicateReview.candidates([
          first,
          purchase(2, description: 'Evening Chai'),
          purchase(3, type: 'income'),
          purchase(4, merchant: 'Another shop'),
          purchase(5, hour: 20),
        ]),
        isEmpty,
      );
      expect(
        TransactionDuplicateReview.candidates([
          first,
          purchase(6),
        ]).single.map((r) => r.id),
        [1, 6],
      );
    },
  );

  testWidgets(
    'repeat review never preselects deletions and preserves a survivor',
    (tester) async {
      Set<int>? chosen;
      await tester.pumpWidget(
        MaterialApp(
          theme: SovereignTheme.materialTheme(Brightness.light),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  chosen = await showDuplicateTransactionReview(context, [
                    [purchase(1), purchase(2)],
                  ]);
                },
                child: const Text('Review'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Review'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Review deletion (0)'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<CheckboxListTile>(find.byKey(const ValueKey('repeat-1')))
            .value,
        false,
      );
      expect(
        tester
            .widget<CheckboxListTile>(find.byKey(const ValueKey('repeat-2')))
            .value,
        false,
      );
      await tester.tap(find.byKey(const ValueKey('repeat-2')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CheckboxListTile>(find.byKey(const ValueKey('repeat-1')))
            .onChanged,
        isNull,
      );
      await tester.tap(find.text('Review deletion (1)'));
      await tester.pumpAndSettle();
      expect(chosen, {2});
    },
  );

  testWidgets(
    'zero EMI duration reports validation without a build exception',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: SovereignTheme.materialTheme(Brightness.light),
          home: const InvestmentCalculatorScreen(),
        ),
      );
      await tester.tap(find.text('EMI'));
      await tester.pumpAndSettle();
      final tenure = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Loan Tenure',
      );
      await tester.ensureVisible(tenure);
      await tester.enterText(tenure, '0');
      final button = find.text('Calculate EMI');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        find.text('Enter a whole duration from 1 to 100 years.'),
        findsOneWidget,
      );
      expect(find.text('EMI Breakdown'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test('cash-flow score does not pretend to measure emergency-fund runway', () {
    expect(FinancialCalculator.calculateCashFlowScore(100000, 50000), 71);
    expect(FinancialCalculator.calculateCashFlowScore(10000, 5000), 71);
    expect(FinancialCalculator.calculateCashFlowScore(5000, 10000), 14);
    final fund = FinancialCalculator.calculateEmergencyFundStatus(
      currentSavings: 300000,
      monthlyExpenses: 50000,
    );
    expect(fund['months_covered'], 6);
    expect(
      math.max(0, 100000 - 50000) / 50000,
      1,
    ); // Surplus ratio is not six months of liquid savings.
  });

  group('real database regressions', () {
    late Database db;
    late DatabaseHelper ledger;
    late DataService service;
    setUp(() async {
      db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
      ledger = DatabaseHelper.forTesting(db);
      service = DataService.forTesting(ledger);
      await db.execute(
        '''CREATE TABLE transactions (id INTEGER PRIMARY KEY, amount REAL, description TEXT, category TEXT, date TEXT, type TEXT, merchant TEXT)''',
      );
      await db.execute(
        '''CREATE TABLE goals (id INTEGER PRIMARY KEY, name TEXT, target_amount REAL, saved_amount REAL, deadline TEXT)''',
      );
      // Start with v18 schema to exercise the actual non-destructive migration.
      await db.execute(
        '''CREATE TABLE scheduled_payments (id INTEGER PRIMARY KEY, name TEXT, amount REAL, category TEXT, due_date TEXT, frequency TEXT, is_autopay INTEGER DEFAULT 0, is_active INTEGER DEFAULT 1)''',
      );
    });
    tearDown(() => db.close());
    test(
      'confirmed scheduled-payment payload validates and commits exactly once',
      () async {
        await DatabaseHelper.migrateScheduledPaymentAnchors(db);
        final tools = LocalToolsService();
        final proposed = tools.prepareCreateScheduledPayment(
          'Electricity',
          1500,
          'Utilities',
          '2026-10-15',
          'monthly',
        );
        final confirmed = tools.confirmAction(proposed['action_id'] as String);
        final data = Map<String, dynamic>.from(confirmed['action_data'] as Map);
        expect(data, proposed['action_data']);
        expect(
          FinancialActionValidator.validate('create_scheduled_payment', data),
          isNull,
        );
        final writer = ConfirmedFinancialWriteService(database: db);
        await writer.commit(
          proposed['action_id'] as String,
          'create_scheduled_payment',
          data,
        );
        await writer.commit(
          proposed['action_id'] as String,
          'create_scheduled_payment',
          data,
        );
        final saved = (await db.query('scheduled_payments')).single;
        expect(saved['due_date'], '2026-10-15');
        expect(saved['is_active'], 1);
      },
    );
    test(
      'v18 records survive anchor migration; repeated marks persist January day',
      () async {
        await db.insert('scheduled_payments', {
          'id': 1,
          'name': 'Rent',
          'amount': 1500,
          'category': 'Rent',
          'due_date': '2026-01-31',
          'frequency': 'monthly',
        });
        await DatabaseHelper.migrateScheduledPaymentAnchors(db);
        await DatabaseHelper.migrateScheduledPaymentAnchors(db);
        expect(
          (await db.query(
            'scheduled_payments',
          )).single['recurrence_anchor_date'],
          '2026-01-31',
        );
        expect(
          (await service.markPaymentPaid('local', 1))!.dueDate,
          '2026-02-28',
        );
        expect(
          (await service.markPaymentPaid('local', 1))!.dueDate,
          '2026-03-31',
        );
        expect((await db.query('scheduled_payments')).single['amount'], 1500);
        expect(
          (await db.query(
            'scheduled_payments',
          )).single['recurrence_anchor_date'],
          '2026-01-31',
        );
        expect(await service.markPaymentPaid('local', 999), isNull);
      },
    );
    test(
      'editing a due date resets the stored recurrence anchor deliberately',
      () async {
        await DatabaseHelper.migrateScheduledPaymentAnchors(db);
        final id = await ledger.createScheduledPayment({
          'name': 'Rent',
          'amount': 1500,
          'category': 'Rent',
          'due_date': '2026-01-31',
          'frequency': 'monthly',
        });
        await service.markPaymentPaid('local', id);
        final result = await service.updateScheduledPayment(
          userId: 'local',
          paymentId: id,
          dueDate: '2026-02-20',
        );
        expect(result!.dueDate, '2026-02-20');
        expect(
          (await service.markPaymentPaid('local', id))!.dueDate,
          '2026-03-20',
        );
        expect(
          (await db.query(
            'scheduled_payments',
          )).single['recurrence_anchor_date'],
          '2026-02-20',
        );
      },
    );

    test(
      'new schedules keep anchors; one-off payments become inactive',
      () async {
        await DatabaseHelper.migrateScheduledPaymentAnchors(db);
        final id = await ledger.createScheduledPayment({
          'name': 'Invoice',
          'amount': 100,
          'category': 'Other',
          'due_date': '2026-10-05',
          'frequency': 'once',
        });
        expect((await service.markPaymentPaid('local', id))!.status, 'paid');
        expect(await service.markPaymentPaid('local', id), isNull);
        expect(
          (await db.query(
            'scheduled_payments',
          )).single['recurrence_anchor_date'],
          '2026-10-05',
        );
      },
    );
    test(
      'DataService forwards all transaction filters before pagination',
      () async {
        for (var i = 1; i <= 6; i++) {
          await db.insert('transactions', {
            'id': i,
            'amount': i * 100,
            'description': 'Fixture $i',
            'category': i == 4 ? 'Other' : 'Food',
            'type': i == 5 ? 'income' : 'expense',
            'date': '2026-10-0$i',
          });
        }
        final rows = await service.getTransactions(
          'local',
          category: 'Food',
          type: 'expense',
          startDate: '2026-10-02',
          endDate: '2026-10-05',
          limit: 1,
          offset: 1,
        );
        expect(rows.map((r) => r.id), [2]);
      },
    );
    test(
      'largest expenses span the entire month and exclude income and other months',
      () async {
        final fixtures = [
          [1, 9999, '2026-10-01', 'expense'],
          [2, 4000, '2026-10-02T12:00:00', 'expense'],
          [3, 2000, '2026-10-03', 'expense'],
          [4, 10, '2026-10-28', 'expense'],
          [5, 20, '2026-10-29', 'expense'],
          [6, 30, '2026-10-31', 'expense'],
          [7, 50000, '2026-10-20', 'income'],
          [8, 90000, '2026-11-01', 'expense'],
          [9, 90000, '2026-09-30', 'expense'],
        ];
        for (final row in fixtures) {
          await db.insert('transactions', {
            'id': row[0],
            'amount': row[1],
            'date': row[2],
            'type': row[3],
            'description': 'Fixture',
            'category': 'Other',
          });
        }
        final largest = await ledger.getLargestExpenseTransactions(
          startDate: '2026-10-01',
          endDate: '2026-10-31',
        );
        expect(largest.map((r) => r['id']), [1, 2, 3]);
      },
    );
    test('missing goal returns null and preserves other goals', () async {
      await db.insert('goals', {
        'id': 1,
        'name': 'Travel',
        'target_amount': 10000,
        'saved_amount': 100,
      });
      expect(
        await service.addFundsToGoal(userId: 'local', goalId: 999, amount: 500),
        isNull,
      );
      expect((await db.query('goals')).single['saved_amount'], 100);
      expect(
        (await service.addFundsToGoal(
          userId: 'local',
          goalId: 1,
          amount: 500,
        ))!.currentAmount,
        600,
      );
    });
  });
}
