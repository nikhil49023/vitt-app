// ignore_for_file: avoid_print
import 'package:flutter_test/flutter_test.dart';
import 'package:vitt_app/core/services/smallm_companion_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Smallm Companion Engine Queries Test Suite', () {
    final engine = SmallmCompanionEngine();
    const testUserId = 'test_user_001';

    test('1. Greeting Query', () async {
      final res = await engine.processQuery('hello', userId: testUserId);
      expect(res.response, contains('VITT AI Companion'));
      print('\n--- Query: "hello" ---');
      print(res.response);
    });

    test('2. SIP Calculation Query', () async {
      final res = await engine.processQuery('Calculate SIP of ₹5000 for 5 years at 12%', userId: testUserId);
      expect(res.response, contains('SIP Investment Calculation'));
      expect(res.response, contains('Total Capital Invested'));
      expect(res.response, contains('3,00,000'));
      print('\n--- Query: "Calculate SIP of ₹5000 for 5 years at 12%" ---');
      print(res.response);
    });

    test('3. EMI Calculation Query', () async {
      final res = await engine.processQuery('What is my EMI for ₹10 lakh loan at 9.5% for 15 years?', userId: testUserId);
      expect(res.response, contains('Loan EMI Calculation'));
      expect(res.response, contains('Monthly EMI'));
      print('\n--- Query: "What is my EMI for ₹10 lakh loan at 9.5% for 15 years?" ---');
      print(res.response);
    });

    test('4. Tax Comparison Query', () async {
      final res = await engine.processQuery('Compare old vs new tax regime for 12 lakh income', userId: testUserId);
      expect(res.response, contains('Old vs New Tax Regime Comparison'));
      expect(res.response, contains('New Tax Regime'));
      print('\n--- Query: "Compare old vs new tax regime for 12 lakh income" ---');
      print(res.response);
    });

    test('5. FIRE Number Query', () async {
      final res = await engine.processQuery('What is my FIRE number if monthly expenses are ₹40,000?', userId: testUserId);
      expect(res.response, contains('FIRE (Financial Independence Retire Early) Analysis'));
      expect(res.response, contains('Standard FIRE'));
      print('\n--- Query: "What is my FIRE number if monthly expenses are ₹40,000?" ---');
      print(res.response);
    });

    test('6. Emergency Fund Query', () async {
      final res = await engine.processQuery('How much emergency fund do I need if expenses are 30k?', userId: testUserId);
      expect(res.response, contains('Emergency Fund Blueprint'));
      print('\n--- Query: "How much emergency fund do I need if expenses are 30k?" ---');
      print(res.response);
    });

    test('7. Step-Up SIP Query', () async {
      final res = await engine.processQuery('SIP of 10000 with 10% annual step-up for 15 years at 12%', userId: testUserId);
      expect(res.response, contains('Step-Up SIP Investment Calculation'));
      expect(res.response, contains('₹10,000'));
      print('\n--- Query: "SIP of 10000 with 10% annual step-up for 15 years at 12%" ---');
      print(res.response);
    });

    test('8. Lumpsum Compound Growth Query', () async {
      final res = await engine.processQuery('If I invest 2 lakh for 10 years at 14% CAGR', userId: testUserId);
      expect(res.response, contains('Lumpsum Compound Growth'));
      expect(res.response, contains('₹2,00,000'));
      print('\n--- Query: "If I invest 2 lakh for 10 years at 14% CAGR" ---');
      print(res.response);
    });

    test('9. Add Expense Action Query', () async {
      final res = await engine.processQuery('Add expense ₹450 for Grocery Shopping', userId: testUserId);
      expect(res.actionTaken, isTrue);
      expect(res.actionType, equals('add_transaction'));
      expect(res.actionData?['amount'], equals(450.0));
      print('\n--- Query: "Add expense ₹450 for Grocery Shopping" ---');
      print(res.response);
      print('Action Type: ${res.actionType}, Action Data: ${res.actionData}');
    });

    test('10. Create Budget Action Query', () async {
      final res = await engine.processQuery('Set monthly budget 6000 for Food', userId: testUserId);
      expect(res.actionTaken, isTrue);
      expect(res.actionType, equals('create_budget'));
      expect(res.actionData?['amount'], equals(6000.0));
      print('\n--- Query: "Set monthly budget 6000 for Food" ---');
      print(res.response);
      print('Action Type: ${res.actionType}, Action Data: ${res.actionData}');
    });

    test('11. 50/30/20 Advisory Rule Query', () async {
      final res = await engine.processQuery('What is the 50/30/20 rule?', userId: testUserId);
      expect(res.response, contains('50/30/20 Budgeting Principle'));
      print('\n--- Query: "What is the 50/30/20 rule?" ---');
      print(res.response);
    });
  });
}
