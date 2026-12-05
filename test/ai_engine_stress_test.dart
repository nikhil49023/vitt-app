import 'package:flutter_test/flutter_test.dart';
import 'package:vitt_app/core/services/smallm_companion_engine.dart';
import 'package:vitt_app/core/services/local_tools_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'repeated deterministic calculations preserve exact zero-rate results',
    () async {
      final tools = LocalToolsService();
      for (var i = 1; i <= 100; i++) {
        final result = await tools.executeTool('calculate_emi', {
          'principal': i * 12000,
          'annual_rate': 0,
          'tenure_months': 12,
        });
        expect(result['emi'], i * 1000);
      }
    },
  );
  test(
    'income and expense requests preserve direction and draft amount',
    () async {
      final engine = SmallmCompanionEngine();
      final income = await engine.processQuery(
        'Add income 85000 salary from TCS',
        userId: 'test_user',
      );
      expect(income.actionType, 'add_transaction');
      expect(income.actionData?['amount'], 85000);
      expect(income.actionData?['type'], 'income');
      final expense = await engine.processQuery(
        'Add expense 450 for Starbucks coffee',
        userId: 'test_user',
      );
      expect(expense.actionType, 'add_transaction');
      expect(expense.actionData?['amount'], 450);
      expect(expense.actionData?['type'], 'expense');
    },
  );
  test('SIP answer includes capital and explicit assumptions', () async {
    final result = await SmallmCompanionEngine().processQuery(
      'SIP 5000 for 10 years at 12%',
      userId: 'test_user',
    );
    expect(result.response, contains('6,00,000'));
    expect(result.response, contains('12.0%'));
    expect(result.response, contains('10 years'));
    expect(result.actionTaken, false);
  });
  test('unverified tax rules never produce a personal tax verdict', () async {
    final result = await SmallmCompanionEngine().processQuery(
      'Tax on 15 lakh income',
      userId: 'test_user',
    );
    expect(result.response, contains('tax-year rules are verified'));
    expect(result.response, isNot(contains('better for you')));
    expect(result.actionTaken, false);
  });
}
